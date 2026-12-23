## Dove cercare sul PC le mappe già installate per altri giochi ritmici.
## Le radici arrivano come parametri: la ricerca si prova senza quei giochi installati.
class_name SongSources
extends RefCounted

const KIND_OSU := "osu"
const KIND_SM := "sm"


## Cartella da usare: quella scelta a mano se esiste ancora, altrimenti la prima trovata, "" se nessuna.
static func locate(kind: String, chosen: String) -> String:
	if chosen != "" and DirAccess.dir_exists_absolute(chosen):
		return chosen
	var places: PackedStringArray = osu_places(OS.get_environment("LOCALAPPDATA"), drives()) \
			if kind == KIND_OSU else sm_places(drives())
	return first_existing(places)


static func first_existing(places: PackedStringArray) -> String:
	for p in places:
		if DirAccess.dir_exists_absolute(p):
			return p
	return ""


## Dischi del PC ("C:/", "D:/"); vuoto fuori da Windows.
static func drives() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if OS.get_name() != "Windows":
		return out
	for i in DirAccess.get_drive_count():
		var letter: String = DirAccess.get_drive_name(i)
		if letter.length() >= 2 and letter[1] == ":":
			out.append(letter.left(2) + "/")
	return out


## Set .osu: per ogni installazione possibile, prima la cartella scritta nella sua configurazione.
static func osu_places(local_app_data: String, roots: PackedStringArray) -> PackedStringArray:
	var installs: PackedStringArray = PackedStringArray()
	if local_app_data != "":
		installs.append(local_app_data.replace("\\", "/").path_join("osu!"))
	for root in roots:
		installs.append(root.path_join("osu!"))
		installs.append(root.path_join("Games/osu!"))
	var out: PackedStringArray = PackedStringArray()
	for install in installs:
		if not DirAccess.dir_exists_absolute(install):
			continue
		for f in DirAccess.get_files_at(install):
			if f.begins_with("osu!.") and f.get_extension().to_lower() == "cfg":
				var folder: String = beatmap_directory(FileAccess.get_file_as_string(install.path_join(f)), install)
				if folder != "":
					out.append(folder)
		out.append(install.path_join("Songs"))
	return out


## Valore di BeatmapDirectory (assoluto o relativo all'installazione), "" se manca.
static func beatmap_directory(config: String, install: String) -> String:
	for line in config.split("\n"):
		if line.get_slice("=", 0).strip_edges() == "BeatmapDirectory" and line.contains("="):
			var value: String = line.substr(line.find("=") + 1).strip_edges().replace("\\", "/")
			if value == "":
				return ""
			return value if value.is_absolute_path() else install.path_join(value)
	return ""


static func sm_places(roots: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for root in roots:
		for install in ["Games/Etterna", "Etterna", "Program Files/Etterna", "Program Files (x86)/Etterna"]:
			out.append(root.path_join(install).path_join("Songs"))
	return out


## Se si sceglie la cartella del gioco invece di Songs, si usa la Songs che contiene.
static func songs_folder(picked: String) -> String:
	var inner: String = picked.path_join("Songs")
	return inner if DirAccess.dir_exists_absolute(inner) else picked


## True se la cartella è la libreria di Ritmo4K o ne fa parte: non può essere un'origine.
static func is_own_library(folder: String, songs_root: String = "user://songs") -> bool:
	var own: String = _normal(songs_root) + "/"
	return (_normal(folder) + "/").begins_with(own)


static func _normal(path: String) -> String:
	return ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path().trim_suffix("/").to_lower()
