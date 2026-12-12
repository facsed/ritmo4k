## Regressione v0.6 (piano 3.3): coda di importazione di massa.
extends TestCase


func test_gruppo_misto() -> void:
	var q := ImportQueue.new()
	var a: ImportQueue.ImportJob = q.enqueue("C:/dl/uno.osz", 100, 1)
	var b: ImportQueue.ImportJob = q.enqueue("C:/dl/due.osz", 200, 2)
	var dup: ImportQueue.ImportJob = q.enqueue("C:/dl/copia di uno.osz", 100, 3)
	var bad: ImportQueue.ImportJob = q.enqueue("C:/dl/rotto.zip", 50, 4)
	var skin: ImportQueue.ImportJob = q.enqueue("C:/dl/skin.osk", 300, 5)
	var txt: ImportQueue.ImportJob = q.enqueue("C:/dl/leggimi.txt", 10, 6)
	assert_null(q.enqueue("C:\\dl\\uno.osz", 100, 1), "stesso file già in coda")
	assert_eq(txt.status, ImportQueue.Status.SKIPPED, ".txt ignorato")
	assert_eq(skin.kind, ImportQueue.Kind.SKIN_OSK)
	assert_eq(bad.kind, ImportQueue.Kind.PACK_ZIP)
	# l'adattatore elabora uno alla volta; l'errore sul .zip non ferma i successivi
	var hashes: Dictionary = {a: "h1", b: "h2", dup: "h1", bad: "h3", skin: "h4"}
	var j: ImportQueue.ImportJob = q.next_job()
	var order: Array[String] = []
	while j != null:
		order.append(j.path.get_file())
		if q.register_hash(j, hashes[j]):
			if j == bad:
				q.complete(j, false, "archivio rovinato")
			elif j == skin:
				q.complete(j, true, "", 0, "Skin Bella")
			else:
				q.complete(j, true, "", 2)
		j = q.next_job()
	assert_eq(order.size(), 5, "tutti i file supportati elaborati")
	assert_eq(dup.status, ImportQueue.Status.DUPLICATE, "stesso contenuto: duplicato saltato")
	var s: ImportQueue.ImportBatchSummary = q.summary()
	assert_eq(s.imported, 3)
	assert_eq(s.duplicates, 1)
	assert_eq(s.failed, 1)
	assert_eq(s.skipped, 1)
	assert_eq(s.maps, 4)
	assert_eq(s.skins, PackedStringArray(["Skin Bella"]))
	assert_eq(s.text(), "3 importati · 1 duplicato · 1 errore · 1 ignorato")
	# riprova falliti: JSON avanti e indietro
	var json: String = ImportQueue.failed_to_json(q.failed_paths())
	assert_eq(ImportQueue.failed_from_json(json), PackedStringArray(["C:/dl/rotto.zip"]))
	assert_eq(ImportQueue.failed_from_json("non json"), PackedStringArray())
	assert_false(q.has_pending())


func test_uri_android_e_contenuto() -> void:
	assert_eq(ImportQueue.classify("content://com.android.providers.downloads.documents/document/1234"), ImportQueue.Kind.UNKNOWN_URI)
	assert_eq(ImportQueue.classify("content://x/document/primary%3ADownload%2Fmappa.osz"), ImportQueue.Kind.BEATMAP_OSZ)
	assert_eq(ImportQueue.kind_from_archive_entries(PackedStringArray(["skin.ini", "mania-note1.png"])), ImportQueue.Kind.SKIN_OSK)
	assert_eq(ImportQueue.kind_from_archive_entries(PackedStringArray(["La mia skin/skin.ini"])), ImportQueue.Kind.SKIN_OSK)
	assert_eq(ImportQueue.kind_from_archive_entries(PackedStringArray(["a.mp3", "a [Facile].osu"])), ImportQueue.Kind.BEATMAP_OSZ)
	assert_eq(ImportQueue.kind_from_archive_entries(PackedStringArray(["Pack/Brano/brano.ssc"])), ImportQueue.Kind.PACK_ZIP)
	assert_eq(ImportQueue.kind_from_archive_entries(PackedStringArray(["foto.jpg"])), ImportQueue.Kind.UNSUPPORTED)
	assert_eq(ImportQueue.classify("D:/Pack", true), ImportQueue.Kind.FOLDER)


func test_nuovo_gruppo_dimentica_i_doppioni() -> void:
	var q := ImportQueue.new()
	var j: ImportQueue.ImportJob = q.enqueue("a.osz", 1, 1)
	q.next_job()
	q.register_hash(j, "h")
	q.complete(j, true)
	q.start_new_batch()
	var k: ImportQueue.ImportJob = q.enqueue("a.osz", 1, 1)
	assert_not_null(k, "nuovo gruppo: si può reimportare")
	q.next_job()
	assert_true(q.register_hash(k, "h"))
