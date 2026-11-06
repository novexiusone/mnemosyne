import { folderPath } from "@/features/decks/library-model";
import { useState, type ReactNode } from "react";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import type { Deck } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { Dialog, DialogClose, DialogContent, DialogTrigger } from "@/components/arc/dialog/dialog";
import { Button } from "@/components/arc/button/button";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { Alert } from "@/components/arc/alert/alert";
import { Input } from "@/components/arc/input/input";
import { NumberField } from "@/components/arc/number-field/number-field";
import { FolderPicker } from "@/features/decks/folder-picker";
import { IdentityFields } from "@/features/decks/identity-fields";

type DeckDialogProps = {
  /** Omit it to open the dialog through `open` from outside. */
  trigger?: ReactNode;
  deck?: Deck;
  /** Where a new deck goes; the top level when missing. */
  defaultFolderId?: string;
  open?: boolean;
  onOpenChange?: (open: boolean) => void;
  /** Without a trigger Radix has nowhere to return focus to, so the owner decides. */
  onCloseAutoFocus?: (event: Event) => void;
};

export function DeckDialog({
  trigger,
  deck,
  defaultFolderId,
  open: controlledOpen,
  onOpenChange,
  onCloseAutoFocus,
}: DeckDialogProps) {
  const { data: folders } = useData(api.listFolders, []);
  const [uncontrolledOpen, setUncontrolledOpen] = useState(false);
  const open = controlledOpen ?? uncontrolledOpen;
  const [formOpen, setFormOpen] = useState(false);
  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [limit, setLimit] = useState(20);
  const [favorite, setFavorite] = useState(false);
  const [folderId, setFolderId] = useState("");
  const [icon, setIcon] = useState("lucide:Layers3");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const { t, language } = useI18n();

  // Compared during render because a controlled dialog opens without any callback into this component.
  if (open !== formOpen) {
    setFormOpen(open);
    if (open) {
      setName(deck?.name ?? "");
      setDescription(deck?.description ?? "");
      setLimit(deck?.new_cards_per_day ?? 20);
      setFavorite(deck?.favorite ?? false);
      setFolderId(deck?.folder_id ?? defaultFolderId ?? "");
      setIcon(deck?.icon || "lucide:Layers3");
      setError("");
    }
  }

  function setOpen(nextOpen: boolean) {
    setUncontrolledOpen(nextOpen);
    onOpenChange?.(nextOpen);
  }

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError("");
    const input = {
      name: name.trim(),
      description,
      favorite,
      new_cards_per_day: limit,
      folder_id: folderId || null,
      icon,
    };
    try {
      if (deck) await api.updateDeck(deck.id, input);
      else await api.createDeck(input);
      notifyDataChanged();
      setOpen(false);
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      {trigger && <DialogTrigger asChild>{trigger}</DialogTrigger>}
      <DialogContent
        onCloseAutoFocus={onCloseAutoFocus}
        title={t(deck ? "Deck bearbeiten" : "Neues Deck")}
      >
        <form onSubmit={submit} className="flex flex-col gap-3">
          <IdentityFields
            kind="deck"
            icon={icon}
            onIconChange={(next) => setIcon(next || "lucide:Layers3")}
            name={name}
            onNameChange={setName}
            nameLabel={t("Name")}
            namePlaceholder={t("z. B. Spanisch A1")}
          />
          <Input
            label={t("Beschreibung (optional)")}
            value={description}
            onChange={(event) => setDescription(event.target.value)}
          />
          <div className="grid grid-cols-2 items-start gap-3">
            <FolderPicker
              label={t("Ordner")}
              value={folderId || "__root"}
              onChange={(value) => setFolderId(value === "__root" ? "" : value)}
              options={[
                { value: "__root", label: t("Kein Ordner") },
                ...folders.map((folder) => ({
                  value: folder.id,
                  label: folderPath(folder, folders),
                })),
              ]}
            />
            {/* The small size is what matches the 36px fields next to it; the rest keeps its look in line with them. */}
            <div className="[--border:var(--border-strong)] [--number-field-width:100%] [&_label]:text-sm!">
              <NumberField
                size="sm"
                stepLabels={{ increase: t("{label} erhöhen"), decrease: t("{label} verringern") }}
                label={t("Neue Karten pro Tag")}
                value={limit}
                onValueChange={setLimit}
                min={0}
                max={9999}
                locale={language === "de" ? "de-DE" : "en-US"}
              />
            </div>
          </div>
          {error && (
            <Alert tone="danger" title={t("Fehler")}>
              {t(error)}
            </Alert>
          )}
          <div className="mt-1 flex items-center justify-end gap-2">
            <div className="mr-auto">
              <Checkbox
                label={t("Favorit")}
                checked={favorite}
                onCheckedChange={(checked) => setFavorite(checked === true)}
              />
            </div>
            <DialogClose asChild>
              <Button type="button" variant="secondary">
                {t("Abbrechen")}
              </Button>
            </DialogClose>
            <Button type="submit" loading={busy} disabled={!name.trim()}>
              {t(deck ? "Speichern" : "Deck erstellen")}
            </Button>
          </div>
        </form>
      </DialogContent>
    </Dialog>
  );
}
