import type { EditorView } from "@codemirror/view";
import { ArrowUpDown } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { Input } from "@/components/arc/input/input";
import { Textarea } from "@/components/arc/textarea/textarea";
import { MarkdownView } from "@/components/markdown";
import { cardIndices } from "./card-kinds";
import { MarkdownField } from "./editor/markdown-field";
import { OcclusionEditor } from "./occlusion-editor";
import type { NoteFields } from "./use-note-form";

interface FieldProps {
  fields: NoteFields;
  update: (patch: Partial<NoteFields>) => void;
  onFocusEditor: (editor: EditorView) => void;
  onError: (message: string) => void;
}

/** The editable content of the card; each card type shows only the sides it has. */
export function CardFields(props: FieldProps) {
  const { kind } = props.fields;
  if (kind === "cloze") return <ClozeFields {...props} />;
  if (kind === "image_occlusion") return <OcclusionFields {...props} />;
  return <SidedFields {...props} />;
}

function SidedFields({ fields, update, onFocusEditor, onError }: FieldProps) {
  const { t } = useI18n();
  const reversed = fields.kind === "reversed";
  const typein = fields.kind === "typein";
  const frontLabel = reversed ? "Seite A" : typein ? "Frage" : "Vorderseite";
  return (
    <>
      <MarkdownField
        key={`front-${fields.kind}`}
        primary
        label={t(frontLabel)}
        placeholder={t(reversed ? "Begriff oder Aussage" : "Was soll gefragt werden?")}
        value={fields.front}
        onChange={(front) => update({ front })}
        onFocusEditor={onFocusEditor}
        onError={onError}
      />
      <div className="flex items-center gap-2.5 text-muted">
        <div className="h-px flex-1 bg-border" />
        {reversed && (
          <>
            <ArrowUpDown size={16} strokeWidth={1.75} aria-hidden="true" />
            <div className="h-px flex-1 bg-border" />
          </>
        )}
      </div>
      {typein ? (
        <div className="flex flex-col gap-3">
          <Input
            label={t("Richtige Antwort")}
            description={t("Alternativantworten mit | trennen.")}
            value={fields.back}
            onChange={(event) => update({ back: event.target.value })}
          />
          <div className="flex flex-wrap gap-4">
            <Checkbox
              label={t("Groß-/Kleinschreibung beachten")}
              checked={fields.caseSensitive}
              onCheckedChange={(checked) => update({ caseSensitive: checked === true })}
            />
            <Checkbox
              label={t("Leerzeichen ignorieren")}
              checked={fields.ignoreWhitespace}
              onCheckedChange={(checked) => update({ ignoreWhitespace: checked === true })}
            />
          </div>
        </div>
      ) : (
        <MarkdownField
          key={`back-${fields.kind}`}
          size="md"
          label={t(reversed ? "Seite B" : "Rückseite")}
          placeholder={t(reversed ? "Gegenstück dazu" : "Die Antwort")}
          value={fields.back}
          onChange={(back) => update({ back })}
          onFocusEditor={onFocusEditor}
          onError={onError}
        />
      )}
    </>
  );
}

function ClozeFields({ fields, update, onFocusEditor, onError }: FieldProps) {
  const { t } = useI18n();
  const indices = cardIndices("cloze", fields.front, 0);
  return (
    <>
      <MarkdownField
        key="front-cloze"
        primary
        label={t("Text mit Lücken")}
        placeholder={t("Schreibe einen Satz und markiere das Wort, das verdeckt werden soll.")}
        value={fields.front}
        onChange={(front) => update({ front })}
        onFocusEditor={onFocusEditor}
        onError={onError}
      />
      {indices.length > 0 && (
        <div className="mt-auto flex flex-col gap-2 border-t border-border pt-3.5">
          <span className="text-xs font-medium text-muted">
            {t("Daraus entstehen {count} Karten", { count: indices.length })}
          </span>
          {indices.map((index, position) => (
            <div key={index} className="flex gap-2 text-[13px] text-secondary">
              <b className="font-semibold">{position + 1}</b>
              <MarkdownView
                content={fields.front}
                clozeIndex={index}
                revealed={false}
                className="text-[13px]"
              />
            </div>
          ))}
        </div>
      )}
      <ExtraText fields={fields} update={update} />
    </>
  );
}

function OcclusionFields({ fields, update }: FieldProps) {
  return (
    <>
      <OcclusionEditor
        front={fields.front}
        occlusions={fields.occlusions}
        onFrontChange={(front) => update({ front })}
        onChange={(occlusions) => update({ occlusions })}
      />
      <ExtraText fields={fields} update={update} />
    </>
  );
}

/** Older cards may carry text on a back side these types no longer have. It stays editable until it is emptied. */
function ExtraText({ fields, update }: Pick<FieldProps, "fields" | "update">) {
  const { t } = useI18n();
  if (!fields.back.trim()) return null;
  return (
    <Textarea
      label={t("Zusatz (optional)")}
      rows={2}
      value={fields.back}
      onChange={(event) => update({ back: event.target.value })}
    />
  );
}
