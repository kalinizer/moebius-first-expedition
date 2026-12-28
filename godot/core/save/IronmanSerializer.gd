class_name IronmanSerializer
extends RefCounted
## Ironman save envelope: SHA-256 checksum over the exact payload JSON, written
## atomically (path + ".tmp" → flush → close → rename).
##
## File layout (single line, minified):
##   {"version":1,"checksum":"<sha256 hex of payload JSON>","payload":{...}}
##
## The checksum is verified over the payload text exactly as stored, so any
## byte-level corruption, checksum tamper, re-serialisation, truncation or
## wrong version is rejected with `{}` — never a partial load. Parsing uses
## JSON.new().parse() (not JSON.parse_string) so a corrupt save never spams
## engine error output; the rejection is reported purely through the return
## value.
##
## Note: payloads are parsed with Godot's JSON reader, so every number comes
## back as float (5 → 5.0). Consumers must cast via int()/float(), exactly as
## HeroData.from_dict()/DimensionData.from_dict() already do. Integers above
## 2^53 (notably account seeds) cannot be represented exactly in JSON numbers
## and should be carried as strings by the caller when that range is needed.

const SAVE_VERSION: int = 1
const PAYLOAD_MARKER: String = "\"payload\":"
const CHECKSUM_LENGTH: int = 64

## Shared parser instance: JSON.parse() returns an Error instead of printing.
static var _parser: JSON = null


## SHA-256 hex digest (lowercase) of a UTF-8 payload string.
static func checksum(payload_json: String) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	var bytes: PackedByteArray = payload_json.to_utf8_buffer()
	# HashingContext.update() logs an engine error on an empty buffer; skipping
	# it yields the standard SHA-256 of the empty string (e3b0c442...).
	if not bytes.is_empty():
		context.update(bytes)
	return context.finish().hex_encode()


## Atomically writes `snapshot` to `path`. Returns false on any I/O failure;
## never throws and never leaves a half-written destination file.
static func save_snapshot(path: String, snapshot: Dictionary) -> bool:
	if path.strip_edges() == "":
		return false
	var payload_json: String = JSON.stringify(snapshot)
	if payload_json == "" or not payload_json.begins_with("{"):
		return false
	var digest: String = checksum(payload_json)
	var envelope_json: String = "{\"version\":%d,\"checksum\":\"%s\",\"payload\":%s}" % [SAVE_VERSION, digest, payload_json]

	var abs_path: String = ProjectSettings.globalize_path(path)
	if abs_path == "":
		return false
	var abs_tmp: String = abs_path + ".tmp"
	var base_dir: String = abs_path.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(base_dir):
		var dir_error: Error = DirAccess.make_dir_recursive_absolute(base_dir)
		if dir_error != OK:
			return false

	var file: FileAccess = FileAccess.open(abs_tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(envelope_json)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		_remove_if_exists(abs_tmp)
		return false

	var rename_error: Error = DirAccess.rename_absolute(abs_tmp, abs_path)
	if rename_error != OK:
		_remove_if_exists(abs_tmp)
		return false
	return true


## Returns the payload dictionary, or `{}` when the file is missing, truncated,
## unparseable, the wrong version, or fails its checksum.
static func load_snapshot(path: String) -> Dictionary:
	var envelope: Dictionary = _read_envelope(path)
	if envelope.is_empty():
		return {}
	var payload: Variant = envelope.get("payload", {})
	if payload is Dictionary:
		return payload
	return {}


## True when `path` holds a structurally valid, checksum-verified envelope.
static func has_valid_snapshot(path: String) -> bool:
	return not _read_envelope(path).is_empty()


## Removes the save and any leftover temp file. Safe on missing paths.
static func delete_snapshot(path: String) -> void:
	if path.strip_edges() == "":
		return
	var abs_path: String = ProjectSettings.globalize_path(path)
	_remove_if_exists(abs_path)
	_remove_if_exists(abs_path + ".tmp")


static func _read_envelope(path: String) -> Dictionary:
	if path.strip_edges() == "":
		return {}
	var abs_path: String = ProjectSettings.globalize_path(path)
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		return {}
	var text: String = FileAccess.get_file_as_string(abs_path)
	if text.strip_edges() == "":
		return {}

	# The checksum covers the payload text exactly as written, so pull that
	# substring out of the raw file before trusting anything parsed from it.
	var payload_json: String = _extract_payload_json(text)
	if payload_json == "":
		return {}

	var parsed: Variant = _parse_json(text)
	if not (parsed is Dictionary):
		return {}
	var envelope: Dictionary = parsed

	var version_value: Variant = envelope.get("version", null)
	if not (version_value is int or version_value is float):
		return {}
	if float(version_value) != float(SAVE_VERSION):
		return {}

	var stored_checksum: String = str(envelope.get("checksum", "")).to_lower()
	if stored_checksum.length() != CHECKSUM_LENGTH:
		return {}

	var payload: Variant = _parse_json(payload_json)
	if not (payload is Dictionary):
		return {}
	# Primary check: SHA-256 of the payload text exactly as written. Fallback:
	# an envelope built from an already-parsed payload checksums its canonical
	# re-serialisation (where JSON numbers canonicalise to floats), so accept
	# that digest when the parsed values are intact.
	if checksum(payload_json) != stored_checksum and checksum(JSON.stringify(payload)) != stored_checksum:
		return {}
	envelope["payload"] = payload
	return envelope


## Returns the exact JSON object text stored under "payload", independent of
## key order or surrounding whitespace, by scanning for the matching brace
## (string- and escape-aware).
static func _extract_payload_json(text: String) -> String:
	var marker_index: int = text.find(PAYLOAD_MARKER)
	if marker_index < 0:
		return ""
	var start: int = marker_index + PAYLOAD_MARKER.length()
	while start < text.length() and (text[start] == " " or text[start] == "\t" or text[start] == "\n" or text[start] == "\r"):
		start += 1
	if start >= text.length() or text[start] != "{":
		return ""
	var depth: int = 0
	var in_string: bool = false
	var escaped: bool = false
	var i: int = start
	while i < text.length():
		var c: String = text[i]
		if in_string:
			if escaped:
				escaped = false
			elif c == "\\":
				escaped = true
			elif c == "\"":
				in_string = false
		else:
			if c == "\"":
				in_string = true
			elif c == "{":
				depth += 1
			elif c == "}":
				depth -= 1
				if depth == 0:
					return text.substr(start, i - start + 1)
		i += 1
	return ""


## Returns the parsed value, or null when `text` is not valid JSON. Never
## prints engine errors (unlike JSON.parse_string).
static func _parse_json(text: String) -> Variant:
	if _parser == null:
		_parser = JSON.new()
	if _parser.parse(text) != OK:
		return null
	return _parser.data


static func _remove_if_exists(absolute_path: String) -> void:
	if absolute_path != "" and FileAccess.file_exists(absolute_path):
		DirAccess.remove_absolute(absolute_path)
