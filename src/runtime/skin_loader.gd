## Carica le skin (.osk importate in user://skins/<nome>/, skin.ini v2.7, @2x, nomi
## case-insensitive, scaler sicuro per code LN altissime). Interfaccia CONGELATA, proprietario: Agent B.
## Stub dell'Orchestrator: solo skin integrata.
class_name SkinLoader
extends RefCounted

const SKINS_ROOT := "user://skins"


## Skin integrata procedurale (nessuna texture: il playfield disegna da solo).
static func builtin() -> SkinConfig:
	return SkinConfig.new()


## Skin indicata da Settings.skin_name (o integrata).
static func load_by_name(skin_name: String) -> SkinConfig:
	if skin_name == "":
		return builtin()
	return load_skin_dir(SKINS_ROOT.path_join(skin_name))


static func load_skin_dir(folder: String) -> SkinConfig:
	return builtin()


## Nomi delle skin installate (cartelle in user://skins).
static func list_skins() -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(SKINS_ROOT):
		return PackedStringArray()
	return DirAccess.get_directories_at(SKINS_ROOT)


## Importa un .osk, restituisce il nome della skin ("" se fallisce).
static func import_osk(path: String) -> String:
	var name: String = OszImporter.sanitize_name(path.get_file().get_basename())
	return name if OszImporter.extract_zip(path, SKINS_ROOT.path_join(name)) else ""
