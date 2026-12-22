extends SceneTree

# 예제 화면에 버튼이 없어 E2E 여정으로 닿을 수 없는 계약을 확인한다(결제 상태·복원·저장 충돌·팝업 순서·잘못된 설정 값).
# 게임이 결제·복원 화면을 붙이면 그 흐름은 E2E 여정으로 옮긴다.
#   godot --headless --path . --script tests/common/outgame_contract_probe.gd
# 실패하면 exit 1.

const State := preload("res://addons/seorilabs_game/flow/state.gd")
const Services := preload("res://addons/seorilabs_game/services/services.gd")
const Popups := preload("res://addons/seorilabs_game/flow/popup_queue.gd")


class ProductLanguageHost extends "res://addons/seorilabs_game/flow/outgame_main.gd":
	func _language_options() -> Dictionary:
		return {"en": "English", "ko": "한국어", "ja": "日本語"}

class CollectingPort extends RefCounted:
	var enabled := true
	func set_enabled(value: bool) -> bool:
		enabled = value
		return true
	func discard_pending() -> void:
		pass

## 서버를 쓰지 않는 게임: 분석, 계정, 지원코드를 숨기고 자기 지원 링크를 단다.
class LocalOnlyHost extends "res://addons/seorilabs_game/flow/outgame_main.gd":
	var opened: Array = []
	var open_result := OK
	func _init() -> void:
		settings_hidden = ["analytics", "account", "support"]
		config.privacy_url = "https://example.com/privacy/"
		config.analytics_policy_allowed = true
		url_opener = func(url: String) -> int:
			opened.append(url)
			return open_result
		settings_items = func(box: VBoxContainer) -> void:
			_button("Contact", func() -> void: open_url("https://example.com/support/"), box).name = "contact"

class FakeSDK extends Node:
	var calls: Array = []

	func verify_purchase(_proof: Dictionary, callback: Callable) -> void:
		calls.append("verify_purchase")
		callback.call({"ok": false, "pending": true})

	func list_entitlements(callback: Callable) -> void:
		calls.append("list_entitlements")
		callback.call({"ok": true, "result": {"entitlements": []}})


var failures: Array[String] = []


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


# 람다는 바깥 지역 변수에 다시 대입할 수 없으므로 같은 사전을 비우고 채운다.
func _keep(target: Dictionary, result: Dictionary) -> void:
	target.clear()
	target.merge(result)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := ProductLanguageHost.new()
	host.device_locale = "ja_JP"
	host.state.data = {"settings": {"language": "system"}}
	check(host.language() == "ja", "device language ignores a supported product locale")
	host.state.data.settings.language = "en"
	check(host.language() == "en", "device language overrides a manual choice")
	host.state.data.settings.language = "ja"
	host.device_locale = "ko-KR"
	check(host.language() == "ja", "manual product language was ignored")
	host.state.data.settings.language = "system"
	host.device_locale = "fr-FR"
	check(host.language() == "en", "unsupported device language did not fall back")
	host.services.free()
	host.free()
	var dir := "user://outgame-contract-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	await _check_local_only_settings(dir)
	var popups = Popups.new()
	for kind in ["notice", "reward", "maintenance", "consent", "consent"]:
		popups.enqueue(kind)
	check(popups.next().kind == "consent" and popups.items.size() == 3, "popup priority or duplicate")
	popups.dismiss()
	check(popups.next().kind == "maintenance", "popup sequencing")

	var services = Services.new()
	root.add_child(services)
	check(services.commerce_state({"cancelled": true}) == "cancelled", "purchase cancel state")
	check(services.commerce_state({"pending": true}) == "pending", "purchase pending state")
	check(services.commerce_state({"ok": false}) == "failed", "purchase failure state")
	var response: Dictionary = {}
	services.purchase({}, func(result: Dictionary) -> void: _keep(response, result))
	check(response.get("code", "") == "commerce_unsupported", "local purchase must be unsupported")
	services.mode = "server"
	services.claim("local-welcome", func(result: Dictionary) -> void: _keep(response, result))
	check(response.get("code", "") == "service_unconnected", "server claim without SDK must not grant locally")
	var sdk := FakeSDK.new()
	root.add_child(sdk)
	services.configure(sdk, func() -> Dictionary: return {})
	services.purchase({}, func(result: Dictionary) -> void: _keep(response, result))
	check(services.commerce_state(response) == "pending" and sdk.calls.back() == "verify_purchase", "purchase provider state lost")
	services.restore(func(result: Dictionary) -> void: _keep(response, result))
	check(response.get("ok", false) and sdk.calls.back() == "list_entitlements", "restore not connected to the SDK")

	var state = State.new(dir + "/state.json")
	check(state.load_state(), "fresh load")
	var conflict: Dictionary = state.data.duplicate(true)
	conflict.coins += 1
	var merged: Dictionary = state.merge_remote_save(conflict)
	check(not merged.ok and merged.get("localPreserved", false) and state.data.coins == 0, "save conflict overwrote local progress")
	check(not state.setting("music", "invalid") and state.data.settings.music == true, "invalid setting value persisted")
	check(state.setting("language", "ja"), "product language did not persist")
	var restored := State.new(dir + "/state.json")
	check(restored.load_state() and restored.data.settings.language == "ja", "product language was lost at restart")
	check(not restored.setting("language", 1), "non-string language setting persisted")
	check(not state.action_completed("unrelated"), "an unrelated action advanced the guide")

	# 진행 초기화: 제품이 거부하거나 잘못된 값을 주면 저장을 바꾸지 않고, 제품 훅 없이도 공용 진행만 처음으로 돌린다.
	var progressed: Dictionary = state.data.duplicate(true)
	progressed.coins = 7
	progressed.intro_seen = true
	progressed.product = {"level": 3}
	check(state.commit(progressed), "seed progress")
	var before := FileAccess.get_file_as_bytes(dir + "/state.json")
	check(not state.reset_progress(func(_p: Dictionary, _n: Dictionary) -> Variant: return "broken") and state.error == "reset_refused", "invalid product reset accepted")
	check(not state.reset_progress(func(_p: Dictionary, n: Dictionary) -> Dictionary:
		n.coins = -1
		return n) and state.error == "save_schema_invalid", "invalid reset state accepted")
	check(FileAccess.get_file_as_bytes(dir + "/state.json") == before and state.data.coins == 7, "refused reset changed the save")
	check(state.reset_progress() and state.data.coins == 0 and state.intro_seen() and not state.data.has("product"), "reset without a product hook")
	var unread = State.new(dir + "/unread.json")
	check(not unread.reset_progress() and unread.error == "save_corrupt" and not FileAccess.file_exists(dir + "/unread.json"), "reset before a valid load wrote a save")

	if failures.is_empty():
		print("Outgame contract probe passed: popups, commerce states, restore, conflict, invalid setting, progress reset")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _check_local_only_settings(dir: String) -> void:
	var host := LocalOnlyHost.new()
	host.device_locale = "en"
	host.analytics.port = CollectingPort.new()
	host.state = State.new(dir + "/local-only.json")
	host.size = Vector2(390, 844)
	root.add_child(host)
	for _i in 6:
		await process_frame
	host._open("settings")
	await process_frame
	for hidden in ["analytics", "support"]:
		check(host.content.find_child(hidden, true, false) == null, "hidden setting is still shown: " + hidden)
	var texts := PackedStringArray()
	for control in host.content.find_children("*", "Control", true, false):
		if control is Label or control is Button:
			texts.append(control.text)
	var shown := "\n".join(texts)
	check(not shown.contains("statistics") and not shown.contains("Collection is currently"), "hidden analytics still explains collection")
	check(not shown.contains("Account and save"), "hidden account entry is still shown")
	check(host.content.find_child("music", true, false) != null and host.content.find_child("language", true, false) != null, "remaining settings disappeared")
	check(not host.analytics.effective and not host.state.analytics_allowed and not host.analytics.port.enabled, "hidden analytics can still collect")
	var contact := host.content.find_child("contact", true, false) as Button
	check(contact != null, "product setting item was not added")
	if contact != null:
		contact.pressed.emit()
	var privacy := host.content.find_child("privacy_url", true, false) as Button
	check(privacy != null, "privacy link is missing")
	if privacy != null:
		privacy.pressed.emit()
	check(host.opened == ["https://example.com/support/", "https://example.com/privacy/"], "links did not use the url opener")
	host.open_result = ERR_UNAVAILABLE
	if privacy != null:
		privacy.pressed.emit()
	await process_frame
	var toasts := PackedStringArray()
	for label in host.layers.find_children("*", "Label", true, false):
		toasts.append(label.text)
	check("\n".join(toasts).contains("could not be opened") and host.screen == "settings", "a failed link was silent or left the screen")
	host.queue_free()
	await process_frame
