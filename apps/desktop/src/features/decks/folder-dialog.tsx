import { useState } from "react";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import type { DeckFolder } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { folderPath, isInsideFolder } from "@/features/decks/library-model";
import { FolderPicker } from "@/features/decks/folder-picker";
import { IdentityFields } from "@/features/decks/identity-fields";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Dialog, DialogClose, DialogContent } from "@/components/arc/dialog/dialog";

const ROOT = "__root";
const DEFAULT_ICON = "lucide:Folder";

/** Creates a folder, inside `parentId` if given, or edits `folder`. Mount it to open it. */
export function FolderDialog({
  folder,
  parentId,
  onClose,
}: {
  folder?: DeckFolder;
  parentId?: string;
  onClose: () => void;
}) {
  const { data: folders } = useData(api.listFolders, []);
  const [name, setName] = useState(folder?.name ?? "");
  const [icon, setIcon] = useState(folder?.icon || DEFAULT_ICON);
  const [parent, setParent] = useState(folder?.parent_id ?? parentId ?? ROOT);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const { t } = useI18n();
  const places = folders.filter((item) => !folder || !isInsideFolder(item.id, folder.id, folders));

  async function save(event: React.FormEvent) {
    event.preventDefault();
    const parent_id = parent === ROOT ? null : parent;
    setBusy(true);
    setError("");
    try {
      if (folder) {
        await api.updateFolder(folder.id, { name: name.trim(), icon });
        if (parent_id !== folder.parent_id) await api.moveFolder(folder.id, parent_id);
      } else {
        await api.createFolder({ name: name.trim(), icon, parent_id });
      }
      notifyDataChanged();
      onClose();
    } catch (reason) {
      setError(errorMessage(reason));
      setBusy(false);
    }
  }

  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent title={t(folder ? "Ordner bearbeiten" : "Neuer Ordner")}>
        <form onSubmit={save} className="flex flex-col gap-3">
          <IdentityFields
            kind="folder"
            icon={icon}
            onIconChange={(next) => setIcon(next || DEFAULT_ICON)}
            name={name}
            onNameChange={setName}
            nameLabel={t("Name")}
            namePlaceholder={t("z. B. Sprachen")}
          />
          <FolderPicker
            label={t("Liegt in")}
            value={parent}
            onChange={setParent}
            options={[
              { value: ROOT, label: t("Oberste Ebene") },
              ...places.map((item) => ({ value: item.id, label: folderPath(item, folders) })),
            ]}
          />
          {error && (
            <Alert tone="danger" title={t("Fehler")}>
              {t(error)}
            </Alert>
          )}
          <div className="mt-1 flex justify-end gap-2">
            <DialogClose asChild>
              <Button type="button" variant="secondary">
                {t("Abbrechen")}
              </Button>
            </DialogClose>
            <Button type="submit" loading={busy} disabled={!name.trim()}>
              {t(folder ? "Speichern" : "Ordner erstellen")}
            </Button>
          </div>
        </form>
      </DialogContent>
    </Dialog>
  );
}
