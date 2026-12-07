extends Node
## Sends champions' titles to the Hall of Titles API (Express + MongoDB).
## Autoload name: HallApi
##   HallApi.submit("Anar", "ARSLAN (LION), THE GER-TOPPLER", "bokh")
## On the website the API is on the same site (/api/titles).
## In the Godot editor it talks to the live site.

signal saved(champion: Dictionary)
signal failed(reason: String)

const LIVE_SITE := "https://naadam-chaos.vercel.app"

## Tests set this to true, so they never write fake champions into the real Hall.
var offline := false


func base_url() -> String:
	if OS.has_feature("web"):
		var origin = JavaScriptBridge.eval("window.location.origin", true)
		if origin is String and origin.begins_with("http"):
			return origin
	return LIVE_SITE


func submit(player_name: String, title: String, event := "bokh") -> void:
	if offline:
		failed.emit.call_deferred("offline (test)")
		return
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	req.request_completed.connect(_on_done.bind(req))
	var body := JSON.stringify({"name": player_name, "title": title, "event": event})
	var err := req.request(base_url() + "/api/titles",
			["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
	if err != OK:
		req.queue_free()
		failed.emit("request error %d" % err)


## Opens the Hall of Titles web page (new tab on the web).
func open_hall() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.open('/hall/','_blank')")
	else:
		OS.shell_open(LIVE_SITE + "/hall/")


## new_tab = true keeps the wrestling match open (used by the pause menu).
func open_archery(new_tab := false) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.open('/archery/','_blank')" if new_tab else "window.location.href='/archery/'")
	else:
		OS.shell_open(LIVE_SITE + "/archery/")


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, req: HTTPRequest) -> void:
	req.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code >= 300:
		failed.emit("HTTP %d (result %d)" % [code, result])
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	saved.emit(data if data is Dictionary else {})
