extends Node
## Talks to the game backend (Express + MongoDB, api/index.js).
## Autoload name: HallApi
##   HallApi.report_match(report)   -> POST /api/matches (match, title, rank, stats)
##   HallApi.submit("Anar", "ARSLAN (LION), THE GER-TOPPLER", "bokh")   -> old POST /api/titles
## On the website the API is on the same site (/api/...).
## In the Godot editor it talks to the live site.

signal saved(champion: Dictionary)       ## champion = the winner's Hall entry ({} for computer wins)
signal match_saved(response: Dictionary) ## the whole server answer of POST /api/matches
signal failed(reason: String)

const LIVE_SITE := "https://naadam-chaos.vercel.app"

## Tests set this to true, so they never write fake champions into the real Hall.
var offline := false
## Tests can point the game at a local server instead (e.g. "http://localhost:8787").
var site_override := ""


func base_url() -> String:
	if site_override != "":
		return site_override
	if OS.has_feature("web"):
		var origin = JavaScriptBridge.eval("window.location.origin", true)
		if origin is String and origin.begins_with("http"):
			return origin
	return LIVE_SITE


## Sends a finished match (see arena.gd match_report()).
func report_match(report: Dictionary) -> void:
	_post("/api/matches", report, "match")


func submit(player_name: String, title: String, event := "bokh") -> void:
	_post("/api/titles", {"name": player_name, "title": title, "event": event}, "title")


func _post(path: String, payload: Dictionary, kind: String) -> void:
	if offline:
		failed.emit.call_deferred("offline (test)")
		return
	var req := HTTPRequest.new()
	req.timeout = 20.0                     # slow school laptops: give the save time
	add_child(req)
	req.request_completed.connect(_on_done.bind(req, kind))
	var err := req.request(base_url() + path,
			["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		req.queue_free()
		failed.emit("request error %d" % err)


## Opens the Hall of Titles web page (new tab on the web).
## champion = a name: opens straight to that champion's page (rank, record, titles).
func open_hall(champion := "") -> void:
	var path := "/hall/"
	if champion != "":
		path += "?c=" + champion.uri_encode()
	if OS.has_feature("web"):
		# JSON.stringify makes a safe JavaScript string, whatever the name holds
		JavaScriptBridge.eval("window.open(%s,'_blank')" % JSON.stringify(path))
	else:
		OS.shell_open(LIVE_SITE + path)


## The website's start screen (all events).
func open_home() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.location.href='/'")
	else:
		OS.shell_open(LIVE_SITE + "/")


## new_tab = true keeps the wrestling match open (used by the pause menu).
func open_archery(new_tab := false) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.open('/archery/','_blank')" if new_tab else "window.location.href='/archery/'")
	else:
		OS.shell_open(LIVE_SITE + "/archery/")


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray,
		req: HTTPRequest, kind: String) -> void:
	req.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code >= 300:
		failed.emit("HTTP %d (result %d)" % [code, result])
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		data = {}
	if kind == "match":
		match_saved.emit(data)
		var champ = data.get("champion")
		saved.emit(champ if champ is Dictionary else {})
	else:
		saved.emit(data)
