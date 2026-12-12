## Regressione v0.6 (piano 3.2): testi lunghi non devono chiedere più spazio del previsto.
## (Il controllo completo, schermata per schermata a 1280×720 e 1600×720, è nello smoke test,
## fase "testi estremi": serve degli autoload.)
extends TestCase

const LONG := "-90OFFSET_ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789"


func test_pill_si_ferma_a_140_px() -> void:
	var l := Label.new()
	l.text = LONG
	UiTextPolicy.pill(l)
	assert_true(l.get_combined_minimum_size().x <= UiTextPolicy.TAG_PILL_MAX_WIDTH_PX + 0.5,
			"larghezza minima %.1f" % l.get_combined_minimum_size().x)
	assert_eq(l.tooltip_text, LONG, "testo intero nel tooltip")
	assert_eq(l.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	l.free()


func test_titolo_non_allarga_la_riga() -> void:
	var row := HBoxContainer.new()
	var l := UiTextPolicy.title(Label.new())
	l.text = LONG + LONG
	row.add_child(l)
	assert_true(row.get_combined_minimum_size().x < 100.0, "la riga non chiede la larghezza del testo")
	row.free()


func test_marquee_larghezza_minima_zero() -> void:
	var m := MarqueeLabel.new(LONG + LONG)
	assert_almost(m.get_combined_minimum_size().x, 0.0, 0.5, "il titolo selezionato non spinge il layout")
	m.size = Vector2(200, 30)
	assert_true(m.is_scrolling(), "titolo lungo: scorre")
	m.text = "Corto"
	assert_false(m.is_scrolling(), "titolo corto: fermo")
	m.free()


func test_cap_flow_quattro_piu_n() -> void:
	var box := HFlowContainer.new()
	for i in 30:
		var l := Label.new()
		l.text = "tag%d" % i
		box.add_child(l)
	var hidden: int = UiTextPolicy.cap_flow(box, UiTextPolicy.TAG_MAX_VISIBLE_COUNT, func(n: int) -> Control:
		var more := Label.new()
		more.text = "+%d" % n
		return more)
	assert_eq(hidden, 26)
	var visible: int = 0
	for c in box.get_children():
		if (c as Control).visible:
			visible += 1
	assert_eq(visible, 5, "4 tag + la pill +26")
	box.free()


func test_multiriga_spezza_i_token() -> void:
	var l := UiTextPolicy.multiline(Label.new())
	l.text = LONG
	assert_eq(l.autowrap_mode, TextServer.AUTOWRAP_ARBITRARY)
	assert_true(l.get_combined_minimum_size().x <= 30.0)
	l.free()
