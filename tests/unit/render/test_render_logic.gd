## Logica dei componenti di rendering: battuta/Kiai, particelle, statistiche dei frame,
## politica dei frame, buffer del MultiMesh delle forme SDF.
extends TestCase


func _map_with_kiai() -> BeatmapData:
	var b := BeatmapData.new()
	var red := TimingPointData.new()
	red.time_ms = 1000.0
	red.beat_length = 500.0
	b.timing_points.append(red)
	var k_on := TimingPointData.new()
	k_on.time_ms = 3000.0
	k_on.uninherited = false
	k_on.kiai = true
	b.timing_points.append(k_on)
	var k_off := TimingPointData.new()
	k_off.time_ms = 5000.0
	k_off.uninherited = false
	b.timing_points.append(k_off)
	return b


func test_beat_tracker() -> void:
	var bt: BeatTracker = BeatTracker.from_beatmap(_map_with_kiai())
	assert_false(bt.is_kiai(2999.0))
	assert_true(bt.is_kiai(3000.0), "Kiai dal punto verde")
	assert_false(bt.is_kiai(5000.0), "e fino al punto che lo spegne")
	assert_almost(bt.beat_ms(1200.0), 500.0)
	assert_almost(bt.beat_fraction(1250.0), 0.5)
	assert_almost(bt.pulse(1000.0), 1.0, 0.001, "impulso pieno sul battito")
	assert_almost(bt.pulse(1400.0), 0.0, 0.001, "spento oltre il 60% della battuta")
	assert_true(bt.pulse(1100.0) > 0.0 and bt.pulse(1100.0) < 1.0)
	var empty: BeatTracker = BeatTracker.from_beatmap(null)
	assert_almost(empty.beat_ms(0.0), 500.0, 0.001, "senza punti rossi: 120 BPM")
	assert_false(empty.is_kiai(0.0))


func test_taiko_overlay_frame() -> void:
	# overlay animato in base alla combo: fermo sotto 50, alternato ogni battuta, poi ogni mezza
	assert_eq(TaikoLayout.overlay_frame(10, 600.0, 500.0), 0)
	assert_eq(TaikoLayout.overlay_frame(60, 100.0, 500.0), 1)
	assert_eq(TaikoLayout.overlay_frame(60, 600.0, 500.0), 0)
	assert_eq(TaikoLayout.overlay_frame(200, 300.0, 500.0), 0, "da 150 cambia ogni mezza battuta")


func test_particle_pool_deterministico() -> void:
	var a := ParticlePool.new(16, 99)
	var b := ParticlePool.new(16, 99)
	a.emit(5, Vector2(10, 10), -PI * 0.5, 1.0, 300.0, 200.0, 4.0, Color.WHITE)
	b.emit(5, Vector2(10, 10), -PI * 0.5, 1.0, 300.0, 200.0, 4.0, Color.WHITE)
	assert_eq(a.update(16.0), 5)
	b.update(16.0)
	for i in 5:
		assert_almost(a.px[i], b.px[i], 0.0001, "stesso seed, stesse traiettorie")
	assert_true(a.py[0] < 10.0, "verso l'alto (y diminuisce)")
	var alive: int = 5
	for k in 30:
		alive = a.update(16.0)
	assert_eq(alive, 0, "muoiono entro la durata")
	# pool circolare: emettere oltre la capacità sovrascrive le più vecchie, senza crescere
	a.emit(40, Vector2.ZERO, 0.0, TAU, 100.0, 500.0, 2.0, Color.RED)
	assert_eq(a.px.size(), 16)
	assert_eq(a.update(1.0), 16)


func test_frame_ring_percentile() -> void:
	var r := PerfOverlay.FrameRing.new(300)
	for i in 300:
		r.push(1.0 if i % 75 != 0 else 50.0)  # 4 picchi su 300
	assert_almost(r.mean(), (296.0 + 200.0) / 300.0, 0.0001)
	assert_almost(r.percentile(0.99), 50.0, 0.0001, "il 99° percentile vede i picchi oltre l'1%")
	assert_almost(r.percentile(0.5), 1.0)
	for i in 300:
		r.push(2.0)
	assert_almost(r.percentile(0.99), 2.0, 0.0001, "buffer circolare: i vecchi valori escono")
	assert_eq(r.count, 300)
	var small := PerfOverlay.FrameRing.new(300)
	small.push(4.0)
	small.push(8.0)
	assert_almost(small.percentile(0.99), 8.0)
	assert_almost(small.max_value(), 8.0)


func test_frame_rate_policy() -> void:
	assert_eq(FrameRatePolicy.vsync_from_name("Mailbox"), DisplayServer.VSYNC_MAILBOX)
	assert_eq(FrameRatePolicy.vsync_from_name("off"), DisplayServer.VSYNC_DISABLED)
	assert_eq(FrameRatePolicy.vsync_from_name("on"), DisplayServer.VSYNC_ENABLED)
	assert_eq(FrameRatePolicy.vsync_from_name("boh"), -1)
	assert_eq(FrameRatePolicy.effective_max_fps(60, true), 0, "Android: mai bloccato a 60")
	assert_eq(FrameRatePolicy.effective_max_fps(144, false), 144)
	assert_eq(FrameRatePolicy.effective_max_fps(-1, false), -1, "PC senza impostazione: non cambiare")


func test_sdf_batch_buffer() -> void:
	var batch := SdfBatch.new(4)
	batch.begin()
	batch.add(SdfBatch.Shape.NOTE, Vector2(100, 50), Vector2(20, 6), Color(1, 0, 0, 0.5), 0.25)
	batch.add_rect(SdfBatch.Shape.CIRCLE, Rect2(0, 0, 10, 10), Color.WHITE)
	for i in 10:
		batch.add(SdfBatch.Shape.RING, Vector2.ZERO, Vector2.ONE, Color.WHITE)
	assert_eq(batch.count, 4, "oltre la capacità le forme vengono scartate")
	# trasformazione: scala = forma + margine del bagliore, origine = centro
	assert_almost(batch.buffer_value(0, 0), 40.0 + SdfBatch.GLOW_PX * 2.0)
	assert_almost(batch.buffer_value(0, 3), 100.0)
	assert_almost(batch.buffer_value(0, 5), 12.0 + SdfBatch.GLOW_PX * 2.0)
	assert_almost(batch.buffer_value(0, 7), 50.0)
	assert_almost(batch.buffer_value(0, 11), 0.5, 0.0001, "alfa del colore")
	assert_almost(batch.buffer_value(0, 12), float(SdfBatch.Shape.NOTE))
	assert_almost(batch.buffer_value(0, 13), 0.25, 0.0001, "bagliore")
	assert_almost(batch.buffer_value(1, 3), 5.0, 0.0001, "centro del rettangolo")
	assert_almost(batch.buffer_value(1, 14), 5.0, 0.0001, "mezza larghezza")
	batch.commit()
	assert_eq(batch.multimesh.visible_instance_count, 4)
	batch.free()


## Codex: con mappe molto dense le forme oltre la capacità sparivano per tutta la partita (le teste
## delle note, disegnate per ultime). Il lotto cresce dopo il primo frame pieno.
func test_sdf_batch_cresce_dopo_un_frame_pieno() -> void:
	var batch := SdfBatch.new(4)
	batch.begin()
	for i in 10:
		batch.add(SdfBatch.Shape.RING, Vector2.ZERO, Vector2.ONE, Color.WHITE)
	batch.commit()
	assert_true(batch.capacity >= 10, "capacità %d" % batch.capacity)
	batch.begin()
	for i in 10:
		batch.add(SdfBatch.Shape.RING, Vector2(i, 0), Vector2.ONE, Color.WHITE)
	batch.commit()
	assert_eq(batch.count, 10, "il frame successivo le disegna tutte")
	assert_eq(batch.multimesh.visible_instance_count, 10)
	assert_almost(batch.buffer_value(9, 3), 9.0)
	# Senza scarti la capacità non cambia: nessuna allocazione nei frame normali.
	var before: int = batch.capacity
	batch.begin()
	batch.add(SdfBatch.Shape.RING, Vector2.ZERO, Vector2.ONE, Color.WHITE)
	batch.commit()
	assert_eq(batch.capacity, before)
	batch.free()
