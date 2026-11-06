import { readFile, writeFile } from "node:fs/promises";

const version = process.argv[2];
if (!version) throw new Error("Version is required");

async function updateJson(path, update) {
  const value = JSON.parse(await readFile(path, "utf8"));
  update(value);
  await writeFile(path, `${JSON.stringify(value, null, 2)}\n`);
}

await updateJson("package.json", (value) => {
  value.version = version;
});
await updateJson("apps/desktop/package.json", (value) => {
  value.version = version;
});
await updateJson("apps/desktop/src-tauri/tauri.conf.json", (value) => {
  value.version = version;
});
await updateJson("package-lock.json", (value) => {
  value.version = version;
  if (value.packages?.[""]) value.packages[""].version = version;
  if (value.packages?.["apps/desktop"]) value.packages["apps/desktop"].version = version;
});

const cargoPath = "apps/desktop/src-tauri/Cargo.toml";
const cargo = await readFile(cargoPath, "utf8");
await writeFile(cargoPath, cargo.replace(/^version = ".*"$/m, `version = "${version}"`));
