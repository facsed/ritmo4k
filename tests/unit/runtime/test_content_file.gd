## File scelti con il selettore di Android: nomi, tipo di archivio e copia temporanea.
## La parte che parla con Java si prova solo su un dispositivo.
extends TestCase

const DIR := "user://test_content_file"


func _zip(name: String, entries: PackedStringArray) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = DIR.path_join(name)
	var zip := ZIPPacker.new()
	zip.open(path)
	for e: String in entries:
		zip.start_file(e)
		zip.write_file("x".to_utf8_buffer())
		zip.close_file()
	zip.close()
	return path


func test_riconosce_indirizzi() -> void:
	assert_true(ContentFile.is_content("content://com.android.providers/document/1"))
	assert_false(ContentFile.is_content("C:/mappe/content.osz"))
	assert_eq(ContentFile.name_from_uri("content://a/document/primary%3ADownload%2FBrano%20Uno.osz"), "Brano Uno.osz")


func test_nome_pulito() -> void:
	assert_eq(ContentFile.clean_name("Brano.osz"), "Brano.osz")
	assert_eq(ContentFile.clean_name("Brano.osz.zip"), "Brano.osz", "aggiunta del browser")
	assert_eq(ContentFile.clean_name("SKIN.OSK"), "SKIN.osk")
	assert_false(ContentFile.clean_name("../../fuori.osz").contains("/"), "niente cartelle")
	assert_false(ContentFile.clean_name("").is_empty())


func test_tipo_dal_contenuto() -> void:
	assert_eq(ContentFile.archive_kind(_zip("a.osz", ["x.osu"])), "osz")
	assert_eq(ContentFile.archive_kind(_zip("senza_nome", ["x.osu"])), "osz")
	assert_eq(ContentFile.archive_kind(_zip("pack.zip", ["p/s/x.sm"])), "zip")
	assert_eq(ContentFile.archive_kind(_zip("skin.zip", ["skin.ini"])), "osk")
	assert_eq(ContentFile.archive_kind(_zip("foto", ["a.png"])), "")
	var f := FileAccess.open(DIR.path_join("nota.txt"), FileAccess.WRITE)
	f.store_string("ciao")
	f.close()
	assert_eq(ContentFile.archive_kind(DIR.path_join("nota.txt")), "")


func test_copia() -> void:
	var source: String = _zip("sorgente", ["x.osu"])
	var got: Dictionary = ContentFile.fetch(source, "Brano", ContentFile.TEMP_ROOT.path_join("prova"))
	assert_eq(got["error"], "")
	assert_eq(str(got["path"]).get_file(), "Brano.osz", "estensione ricavata dal contenuto")
	assert_eq(FileAccess.get_md5(got["path"]), FileAccess.get_md5(source))
	ContentFile.discard(source)
	assert_true(FileAccess.file_exists(source), "fuori dalla cartella temporanea non si cancella")
	ContentFile.discard(got["path"])
	assert_false(FileAccess.file_exists(got["path"]))
	assert_true(str(ContentFile.fetch("content://assente", "a.osz", ContentFile.TEMP_ROOT.path_join("prova"))["error"]) != "")


func test_rifiuto_senza_residui() -> void:
	var dir: String = ContentFile.TEMP_ROOT.path_join("rifiuto")
	assert_true(str(ContentFile.fetch(_zip("foto2", ["a.png"]), "foto.png", dir)["error"]) != "")
	assert_false(DirAccess.dir_exists_absolute(dir), "cartella temporanea vuota rimasta")
