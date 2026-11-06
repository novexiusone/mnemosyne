use crate::db::cloze_indices;
use crate::error::AppError;
use crate::models::Settings;
use crate::secrets;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

const SOURCE_DEPENDENT_PHRASES: &[&str] = &[
    "der text",
    "die text",
    "im text",
    "des textes",
    "im dokument",
    "die quelle",
    "der autor",
    "den autor",
    "im abschnitt",
    "auf seite",
    "oben genannt",
    "zuvor genannt",
    "genannten beispiel",
    "genannte beispiel",
    "erwähnten beispiel",
    "erwähnte beispiel",
    "im beispieltext",
    "im ausgangstext",
    "the text",
    "the document",
    "the author",
    "the source",
    "the passage",
    "above example",
    "mentioned example",
    "in the example",
];

const CARD_KINDS: &[&str] = &["basic", "reversed", "cloze", "typein"];
const MAX_CARDS: usize = 50;
const JSON_SCHEMA: &str = r#"{"deck_name":"...","cards":[{"kind":"basic|reversed|cloze|typein","front":"...","back":"...","hint":"...","tags":"..."}]}"#;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiDraft {
    pub kind: String,
    pub front: String,
    #[serde(default)]
    pub back: String,
    #[serde(default)]
    pub hint: String,
    #[serde(default)]
    pub tags: String,
}

#[derive(Debug, Deserialize)]
pub struct GenerationRequest {
    pub text: String,
    pub kinds: Vec<String>,
    /// `None` leaves the number of cards to the AI.
    pub count: Option<usize>,
    #[serde(default)]
    pub focus: String,
    #[serde(default)]
    pub with_hints: bool,
    /// Fronts of cards that already exist, so "more cards" does not repeat them.
    #[serde(default)]
    pub avoid: Vec<String>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct Generation {
    #[serde(default)]
    pub deck_name: String,
    pub cards: Vec<AiDraft>,
}

#[derive(Debug, Deserialize)]
struct ChatResponse {
    choices: Vec<ChatChoice>,
}

#[derive(Debug, Deserialize)]
struct ChatChoice {
    message: ChatMessage,
}

#[derive(Debug, Deserialize)]
struct ChatMessage {
    content: String,
}

pub async fn generate(
    settings: Settings,
    request: GenerationRequest,
) -> Result<Generation, AppError> {
    validate_input(&settings, &request.text, &request.kinds)?;
    let api_key = required_api_key()?;
    let limit = request.count.unwrap_or(MAX_CARDS).clamp(1, MAX_CARDS);
    let source = request.text.trim();
    let mut generation =
        request_cards(&settings, &api_key, &generation_prompt(&settings, &request)).await?;
    normalize_drafts(&mut generation.cards, limit);
    if generation.cards.iter().any(needs_context) {
        let flagged = generation
            .cards
            .iter()
            .filter(|draft| needs_context(draft))
            .cloned()
            .collect::<Vec<_>>();
        let repair_prompt = format!(
            "Überarbeite die folgenden Lernkarten so, dass sie vollständig ohne Ausgangstext funktionieren. Die aktuellen Karten verweisen auf den Ausgangstext, statt den notwendigen Kontext selbst zu enthalten. Ersetze solche Fragen durch fachlich gleichwertige, eigenständige Fragen. Nenne konkrete Entitäten, Standards, Technologien und Rahmenbedingungen direkt in der Frage. Wenn ein Beispiel nicht vollständig in die Frage passt, stelle eine Frage zum Konzept statt zum Beispiel. Entferne sämtliche Bezüge auf Text, Autor, Dokument, Quelle, Abschnitt, Seite, vorherige Beispiele oder den Leser. Bewahre Kartentyp, Hinweis und Tags. Antworte ausschließlich als JSON-Objekt mit dem Schema {JSON_SCHEMA} und mit genau {count} Karten. Keine Einleitung, keine Codefence.\n\nAUSGANGSTEXT:\n{source}\n\nZU ÜBERARBEITENDE KARTEN:\n{cards}",
            count = flagged.len(),
            cards = serde_json::to_string(&flagged)?,
        );
        let repaired = request_cards(&settings, &api_key, &repair_prompt).await?;
        let mut repaired = repaired.cards.into_iter();
        for draft in generation
            .cards
            .iter_mut()
            .filter(|draft| needs_context(draft))
        {
            if let Some(replacement) = repaired.next() {
                *draft = replacement;
            }
        }
        normalize_drafts(&mut generation.cards, limit);
    }
    generation
        .cards
        .retain(|draft| is_valid(draft, &request.kinds));
    if generation.cards.is_empty() {
        return Err(AppError::Message(
            "Die Antwort enthielt keine eigenständigen Karten. Bitte erneut generieren.".into(),
        ));
    }
    generation.deck_name = generation.deck_name.trim().to_string();
    Ok(generation)
}

/// Rephrases one draft and keeps its card type.
pub async fn rewrite(
    settings: Settings,
    text: String,
    draft: AiDraft,
) -> Result<AiDraft, AppError> {
    let kinds = vec![draft.kind.clone()];
    validate_input(&settings, &text, &kinds)?;
    let api_key = required_api_key()?;
    let prompt = format!(
        "Formuliere die folgende Lernkarte neu, damit sie klarer und präziser wird. Sie fragt dasselbe Wissen ab und behält den Kartentyp. {KIND_RULES}{custom} Die Karte muss ohne den Ausgangstext verständlich sein. Antworte ausschließlich als JSON-Objekt mit dem Schema {JSON_SCHEMA} und genau einer Karte. Keine Einleitung, keine Codefence.\n\nAUSGANGSTEXT:\n{source}\n\nKARTE:\n{card}",
        custom = custom_instructions(&settings.ai_prompt),
        source = text.trim(),
        card = serde_json::to_string(&draft)?,
    );
    let mut generation = request_cards(&settings, &api_key, &prompt).await?;
    normalize_drafts(&mut generation.cards, 1);
    generation
        .cards
        .into_iter()
        .find(|card| is_valid(card, &kinds))
        .ok_or_else(|| {
            AppError::Message(
                "Die Karte konnte nicht neu formuliert werden. Bitte erneut versuchen.".into(),
            )
        })
}

const KIND_RULES: &str = "Regeln je Kartentyp: basic hat Frage in front und Antwort in back. reversed hat in front und back zwei Begriffe oder Aussagen, die in beide Richtungen als Frage funktionieren. cloze hat in front einen Satz mit Lücken wie {{c1::Antwort}} und bei mehreren Lücken {{c2::Antwort}}, back bleibt leer. typein hat eine Frage in front und in back eine sehr kurze, eindeutige Antwort aus wenigen Wörtern ohne Markdown.";

fn generation_prompt(settings: &Settings, request: &GenerationRequest) -> String {
    let amount = match request.count {
        Some(count) => format!("Erzeuge ungefähr {} Karten.", count.clamp(1, MAX_CARDS)),
        None => format!(
            "Erzeuge so viele Karten, wie das Material sinnvoll hergibt, höchstens {MAX_CARDS}."
        ),
    };
    let focus = match request.focus.trim() {
        "" => String::new(),
        focus => format!(" Konzentriere dich auf: {focus}."),
    };
    let hints = if request.with_hints {
        " Gib jeder Karte in hint einen kurzen Hinweis, der hilft, ohne die Antwort zu verraten."
    } else {
        " Lasse hint leer."
    };
    let avoid = if request.avoid.is_empty() {
        String::new()
    } else {
        format!(
            "\n\nDIESE KARTEN GIBT ES SCHON, wiederhole sie nicht und frage anderes Wissen ab:\n{}",
            request.avoid.join("\n")
        )
    };
    format!(
        "Du erstellst präzise, atomare Lernkarten aus dem folgenden Ausgangstext. Verwende nur diese Kartentypen und mische sie sinnvoll: {kinds}. {KIND_RULES} {amount}{focus}{hints} Schlage in deck_name einen kurzen Namen für das Deck vor. Verwende dieselbe Sprache wie der Ausgangstext. Markdown ist erlaubt. Antworte ausschließlich als JSON-Objekt mit dem Schema {JSON_SCHEMA}. Keine Einleitung, keine Codefence.{custom}\n\nEIGENSTÄNDIGKEIT IST ZWINGEND: Jede Karte muss ohne den Ausgangstext vollständig verständlich und eindeutig beantwortbar sein. Nenne konkrete Technologien, Standards, Konzepte, Beispiele und notwendige Rahmenbedingungen direkt in der Frage. Verwende keine Bezüge auf Text, Autor, Dokument, Quelle, Abschnitt, Seite, vorherige Beispiele oder den Leser. Wenn ein Beispiel nicht vollständig in die Frage passt, stelle eine Frage zum zugrunde liegenden Konzept statt zum Beispiel. Auch die Antwort darf keine Quellenbezüge enthalten.\n\nVERBOTEN: \"Welches Beispiel nennt der Text für die Problemdefinition im ML-Lifecycle?\"\nBESSER: \"Welche Aufgabe erfüllt die Problemdefinition im ML-Lifecycle?\" oder \"Warum ist die Problemdefinition im ML-Lifecycle für die spätere Modellbewertung wichtig?\"{avoid}\n\nAUSGANGSTEXT:\n{source}",
        kinds = request.kinds.join(", "),
        custom = custom_instructions(&settings.ai_prompt),
        source = request.text.trim(),
    )
}

fn is_valid(draft: &AiDraft, kinds: &[String]) -> bool {
    let needs_back = matches!(draft.kind.as_str(), "basic" | "reversed" | "typein");
    !draft.front.is_empty()
        && kinds.contains(&draft.kind)
        && (!needs_back || !draft.back.is_empty())
        && !needs_context(draft)
        && (draft.kind != "cloze" || cloze_indices(&draft.front).is_ok())
}

fn required_api_key() -> Result<String, AppError> {
    api_key()?.ok_or_else(|| {
        AppError::Message("Bitte zuerst einen API-Schlüssel in den Einstellungen speichern.".into())
    })
}

/// The user's own instructions refine the cards but cannot replace the JSON
/// contract stated around them.
fn custom_instructions(prompt: &str) -> String {
    let prompt = prompt.trim();
    if prompt.is_empty() {
        String::new()
    } else {
        format!("\n\nZUSÄTZLICHE ANWEISUNGEN DES NUTZERS (das JSON-Schema bleibt verbindlich):\n{prompt}")
    }
}

fn validate_input(settings: &Settings, text: &str, kinds: &[String]) -> Result<(), AppError> {
    if text.trim().is_empty() {
        return Err(AppError::Message(
            "Bitte Text oder eine PDF-Datei bereitstellen.".into(),
        ));
    }
    if kinds.is_empty() || !kinds.iter().all(|kind| CARD_KINDS.contains(&kind.as_str())) {
        return Err(AppError::Message(
            "Bitte mindestens einen unterstützten Kartentyp auswählen.".into(),
        ));
    }
    if settings.ai_base_url.trim().is_empty() || settings.ai_model.trim().is_empty() {
        return Err(AppError::Message(
            "Bitte zuerst Endpunkt und Modell in den Einstellungen konfigurieren.".into(),
        ));
    }
    Ok(())
}

fn normalize_drafts(drafts: &mut Vec<AiDraft>, count: usize) {
    drafts.truncate(count);
    for draft in drafts {
        draft.front = draft.front.trim().to_string();
        draft.back = draft.back.trim().to_string();
        draft.hint = draft.hint.trim().to_string();
        draft.tags = draft.tags.trim().to_string();
    }
}

fn needs_context(draft: &AiDraft) -> bool {
    let content = format!("{} {}", draft.front, draft.back).to_lowercase();
    SOURCE_DEPENDENT_PHRASES
        .iter()
        .any(|phrase| content.contains(phrase))
}

async fn request_cards(
    settings: &Settings,
    api_key: &str,
    prompt: &str,
) -> Result<Generation, AppError> {
    let response = reqwest::Client::new()
        .post(format!("{}/chat/completions", settings.ai_base_url.trim_end_matches('/')))
        .bearer_auth(api_key)
        .json(&json!({
            "model": settings.ai_model,
            "temperature": 0.2,
            "response_format": {"type": "json_object"},
            "messages": [
                {"role": "system", "content": "Du bist ein sorgfältiger Lernkarten-Editor. Jede Karte muss ohne den Ausgangstext verstanden werden."},
                {"role": "user", "content": prompt}
            ]
        }))
        .send()
        .await?;
    let status = response.status();
    let body = response.text().await?;
    if !status.is_success() {
        let detail = serde_json::from_str::<Value>(&body)
            .ok()
            .and_then(|value| {
                value
                    .pointer("/error/message")
                    .and_then(Value::as_str)
                    .map(str::to_string)
            })
            .unwrap_or_else(|| format!("HTTP {status}"));
        return Err(AppError::Message(format!("KI-Anbieter: {detail}")));
    }
    let chat: ChatResponse = serde_json::from_str(&body).map_err(|_| {
        AppError::Message(
            "Der Anbieter hat keine kompatible Chat-Completion-Antwort geliefert.".into(),
        )
    })?;
    let content = chat
        .choices
        .first()
        .map(|choice| choice.message.content.trim())
        .filter(|content| !content.is_empty())
        .ok_or_else(|| AppError::Message("Die KI-Antwort enthält keine Karten.".into()))?;
    let content = content
        .strip_prefix("```json")
        .or_else(|| content.strip_prefix("```"))
        .and_then(|value| value.strip_suffix("```"))
        .unwrap_or(content)
        .trim();
    serde_json::from_str(content)
        .map_err(|_| AppError::Message("Die KI-Antwort war kein gültiges JSON mit Karten.".into()))
}

pub fn set_api_key(api_key: &str) -> Result<(), AppError> {
    if api_key.trim().is_empty() {
        return Err(AppError::Message(
            "Der API-Schlüssel darf nicht leer sein.".into(),
        ));
    }
    secrets::set(secrets::AI_API_KEY, api_key.trim())
}

pub fn api_key() -> Result<Option<String>, AppError> {
    secrets::get(secrets::AI_API_KEY)
}

pub fn clear_api_key() -> Result<(), AppError> {
    secrets::delete(secrets::AI_API_KEY)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn draft(kind: &str, front: &str, back: &str) -> AiDraft {
        AiDraft {
            kind: kind.into(),
            front: front.into(),
            back: back.into(),
            hint: String::new(),
            tags: String::new(),
        }
    }

    #[test]
    fn drafts_must_fit_their_card_type_and_the_selection() {
        let kinds = vec![
            "basic".to_string(),
            "cloze".to_string(),
            "typein".to_string(),
        ];
        assert!(is_valid(&draft("basic", "Frage", "Antwort"), &kinds));
        assert!(!is_valid(&draft("basic", "Frage", ""), &kinds));
        assert!(!is_valid(&draft("typein", "Frage", ""), &kinds));
        assert!(is_valid(&draft("cloze", "Die {{c1::Antwort}}", ""), &kinds));
        assert!(!is_valid(&draft("cloze", "ohne Lücke", ""), &kinds));
        assert!(!is_valid(&draft("reversed", "A", "B"), &kinds));
        assert!(!is_valid(
            &draft("basic", "Was sagt der Text?", "x"),
            &kinds
        ));
    }

    #[test]
    fn a_response_without_optional_fields_still_parses() {
        let generation: Generation =
            serde_json::from_str(r#"{"cards":[{"kind":"cloze","front":"{{c1::x}}"}]}"#).unwrap();
        assert_eq!(generation.deck_name, "");
        assert_eq!(generation.cards[0].hint, "");
    }
}
