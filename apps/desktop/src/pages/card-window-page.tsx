import { useLayoutEffect, useRef } from "react";
import { useI18n } from "@/features/settings/i18n";
import { CardSurface } from "@/features/cards/card-surface";
import { CardWindowFooter, CardWindowHeader } from "@/features/cards/card-window-parts";
import { CollapsibleSection } from "@/features/cards/collapsible-section";
import { HintField } from "@/features/cards/hint-field";
import { useCardWindow } from "@/features/cards/use-card-window";
import { ConfirmDialog } from "@/components/confirm-dialog";
import { Alert } from "@/components/arc/alert/alert";
import { TagInput } from "@/components/arc/tag-input/tag-input";

/** The separate add-card window. It runs outside the main window's shell and providers. */
export function CardWindowPage() {
  const { t } = useI18n();
  const fieldsRef = useRef<HTMLDivElement>(null);
  const cardWindow = useCardWindow(fieldsRef);
  const { form, setActiveEditor } = cardWindow;
  const { fields, update } = form;

  useLayoutEffect(() => {
    document.documentElement.dataset.window = "card";
    return () => {
      delete document.documentElement.dataset.window;
    };
  }, []);

  return (
    <>
      <div className="flex h-screen flex-col bg-background text-foreground">
        <div className="flex-none border-b border-border bg-surface px-4 py-2.5">
          <CardWindowHeader
            kind={fields.kind}
            onKindChange={(kind) => {
              setActiveEditor(null);
              update({ kind });
            }}
            deckId={form.deckId}
            onDeckChange={(deckId) => update({ deckId })}
            decks={cardWindow.decks}
            folders={cardWindow.folders}
            decksLoading={cardWindow.decksLoading}
          />
        </div>
        <div ref={fieldsRef} className="flex min-h-0 flex-1 flex-col gap-3 overflow-y-auto p-4">
          <CardSurface
            key={fields.kind}
            className="min-h-[320px] flex-[1_0_auto]"
            fields={fields}
            update={update}
            indices={form.indices}
            view={cardWindow.view}
            onViewChange={cardWindow.setView}
            activeEditor={cardWindow.activeEditor}
            onFocusEditor={setActiveEditor}
            onError={form.setError}
          />
          {cardWindow.view === "edit" && (
            <>
              <CollapsibleSection label={t("Hinweis")}>
                <HintField
                  className="rounded-control"
                  value={fields.hint}
                  onChange={(hint) => update({ hint })}
                />
              </CollapsibleSection>
              <CollapsibleSection label={t("Tags")}>
                <div className="[&_label]:sr-only">
                  <TagInput
                    labels={{
                      added: t("{tag} hinzugefügt"),
                      removed: t("{tag} entfernt"),
                      remove: t("{tag} entfernen"),
                    }}
                    label={t("Tags")}
                    value={fields.tags.split(/\s+/).filter(Boolean)}
                    onValueChange={(next) => update({ tags: next.join(" ") })}
                    placeholder={t("Tag hinzufügen")}
                  />
                </div>
              </CollapsibleSection>
            </>
          )}
          {cardWindow.error && (
            <Alert tone="danger" title={t("Fehler")}>
              {t(cardWindow.error)}
            </Alert>
          )}
        </div>
        <CardWindowFooter
          busy={form.busy}
          canAdd={cardWindow.deckAvailable}
          noDecks={!cardWindow.decksLoading && !cardWindow.decks.length}
          addedCount={cardWindow.addedCount}
          onAdd={cardWindow.add}
          onClose={cardWindow.requestClose}
        />
      </div>
      <ConfirmDialog
        open={cardWindow.confirmingClose}
        onOpenChange={cardWindow.setConfirmingClose}
        title={t("Änderungen verwerfen?")}
        description={t(
          "Diese Karte wurde noch nicht hinzugefügt. Ihr Inhalt geht beim Schließen verloren.",
        )}
        confirmLabel={t("Verwerfen")}
        onConfirm={cardWindow.closeNow}
      />
    </>
  );
}
