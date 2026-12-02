extends RefCounted
const OPTIONS := {"en": "English", "ko": "한국어"}

static func resolve(selection: String, device_locale: String, options: Dictionary = OPTIONS) -> String:
	if selection in options:
		return selection
	var locale := device_locale.replace("_", "-").to_lower()
	if locale in options:
		return locale
	var family := locale.get_slice("-", 0)
	return family if family in options else "en"

static func text(english: String, korean: String, locale: String) -> String:
	return korean if locale == "ko" and not korean.is_empty() else english
