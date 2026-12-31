extends Node
## İsteğe bağlı Google girişi: oyuncu adını Google'dan alır, ilerlemeyi oyuncunun kendi Google Drive'ındaki
## gizli uygulama klasöründe saklar. Oyunun sunucusu yoktur; şifre oyuna hiç gelmez.
##  - Tarayıcı: Google Identity Services penceresi.
##  - Windows, macOS, Linux: sistem tarayıcısı + PKCE; cevap 127.0.0.1'de tek seferlik bir kapıya gelir.
##  - Android: telefonun kendi Google penceresi (addons/google_giris eklentisi).

signal changed

const SCOPES: String = "openid profile https://www.googleapis.com/auth/drive.appdata"
const FILE_NAME: String = "kayit.json"
const WAIT_SECONDS: float = 180.0

var auth_url: String = "https://accounts.google.com/o/oauth2/v2/auth"
var token_url: String = "https://oauth2.googleapis.com/token"
var api_url: String = "https://www.googleapis.com"
var web_id: String = ""
var desktop_id: String = ""
var desktop_secret: String = ""
## Ekranda gösterilecek son durum.
var status: String = ""
var signed_in: bool = false
var user_name: String = ""

var _token: String = ""
var _file_id: String = ""
var _server: TCPServer
var _peer: StreamPeerTCP
var _request: String = ""
var _verifier: String = ""
var _state: String = ""
var _wait: float = 0.0
var _save_in: float = -1.0
var _uploading: bool = false
var _android: Object
var _android_busy: bool = false
var _js_done: JavaScriptObject
var _js_error: JavaScriptObject


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c: ConfigFile = ConfigFile.new()
	if c.load("res://resources/google.cfg") == OK:
		web_id = c.get_value("google", "web_client_id", "")
		desktop_id = c.get_value("google", "desktop_client_id", "")
		desktop_secret = c.get_value("google", "desktop_client_secret", "")
	if Engine.has_singleton("GoogleGiris"):
		use_android(Engine.get_singleton("GoogleGiris"))
	GameData.saved.connect(func() -> void:
		if signed_in:
			_save_in = 8.0)
	if OS.has_feature("web") and web_id != "":
		JavaScriptBridge.eval("var s=document.createElement('script');s.src='https://accounts.google.com/gsi/client';s.async=true;document.head.appendChild(s)", true)


## Android eklentisini bağlar.
func use_android(plugin: Object) -> void:
	_android = plugin
	# cevap Android'in kendi iş parçacığından gelir, oyununkine aktarılır
	_android.connect("giris_tamam", func(token: String) -> void: _android_done.call_deferred(token, 0))
	_android.connect("giris_hata", func(code: int) -> void: _android_done.call_deferred("", code))


func _android_done(token: String, code: int) -> void:
	if not _android_busy:
		return
	_android_busy = false
	if token != "":
		_got_token(token)
		return
	match code:
		16: _set_status("Giriş iptal edildi.")
		7, 15: _set_status("İnternete bağlanılamadı, yeniden dene.")
		10: _set_status("Google girişi bu sürümde henüz açılmadı.")
		1, 2, 3, 9, 17: _set_status("Google Play Hizmetleri yok veya güncel değil.")
		_: _set_status("Giriş yapılamadı (kod %d)." % code)


## Bu sürümde Google girişi kullanılabilir mi?
func available() -> bool:
	if OS.has_feature("web"):
		return web_id != ""
	if _android:
		return true
	return desktop_id != "" and not OS.has_feature("mobile")


func sign_in() -> void:
	if not available() or signed_in or _server or _android_busy:
		return
	_set_status("Google penceresi açılıyor...")
	if OS.has_feature("web"):
		_js_done = JavaScriptBridge.create_callback(func(a: Array) -> void: _got_token(str(a[0])))
		_js_error = JavaScriptBridge.create_callback(func(_a: Array) -> void: _set_status("Giriş yapılamadı. Açılır pencereye izin verip yeniden dene."))
		var w: JavaScriptObject = JavaScriptBridge.get_interface("window")
		w.nukeGoogleOk = _js_done
		w.nukeGoogleErr = _js_error
		JavaScriptBridge.eval("try{google.accounts.oauth2.initTokenClient({client_id:%s,scope:%s,callback:r=>r.access_token?nukeGoogleOk(r.access_token):nukeGoogleErr(''),error_callback:()=>nukeGoogleErr('')}).requestAccessToken()}catch(e){nukeGoogleErr('')}" % [JSON.stringify(web_id), JSON.stringify(SCOPES)], true)
		return
	if _android:
		_android_busy = true
		_android.call("giris", SCOPES)
		return
	_server = TCPServer.new()
	if _server.listen(0, "127.0.0.1") != OK:
		_stop_server()
		_set_status("Giriş başlatılamadı.")
		return
	var random: Crypto = Crypto.new()
	_verifier = random.generate_random_bytes(32).hex_encode()
	_state = random.generate_random_bytes(16).hex_encode()
	_wait = WAIT_SECONDS
	OS.shell_open(auth_link())


func auth_link() -> String:
	var challenge: String = Marshalls.raw_to_base64(_verifier.sha256_buffer()).replace("+", "-").replace("/", "_").trim_suffix("=")
	return "%s?%s" % [auth_url, _query({"client_id": desktop_id, "redirect_uri": _redirect(), "response_type": "code", "scope": SCOPES,
		"code_challenge": challenge, "code_challenge_method": "S256", "state": _state})]


func sign_out() -> void:
	if OS.has_feature("web") and _token != "":
		JavaScriptBridge.eval("try{google.accounts.oauth2.revoke(%s)}catch(e){}" % JSON.stringify(_token), true)
	if _android:
		_android.call("cikis")
	signed_in = false
	_token = ""
	_file_id = ""
	_save_in = -1.0
	_set_status("")


func _redirect() -> String:
	return "http://127.0.0.1:%d" % _server.get_local_port()


func _query(d: Dictionary) -> String:
	var out: PackedStringArray = []
	for k: String in d:
		out.append("%s=%s" % [k, str(d[k]).uri_encode()])
	return "&".join(out)


func _set_status(text: String) -> void:
	status = text
	changed.emit()


func _stop_server() -> void:
	if _server:
		_server.stop()
	_server = null
	_peer = null
	_request = ""


func _process(delta: float) -> void:
	if _server:
		_wait -= delta
		if _wait <= 0.0:
			_stop_server()
			_set_status("Giriş zaman aşımına uğradı.")
		else:
			_poll_server()
	if _save_in > 0.0 and not _uploading:
		_save_in -= delta
		if _save_in <= 0.0:
			_upload()


## Tarayıcının 127.0.0.1'e getirdiği tek satırlık cevabı okur.
func _poll_server() -> void:
	if _peer == null and _server.is_connection_available():
		_peer = _server.take_connection()
		_request = ""
	if _peer == null:
		return
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or _request.length() > 8192:
		_peer = null
		return
	var n: int = _peer.get_available_bytes()
	if n > 0:
		_request += _peer.get_utf8_string(n)
	if not _request.contains("\r\n\r\n"):
		return
	var args: Dictionary = {}
	for part: String in _request.get_slice(" ", 1).get_slice("?", 1).split("&"):
		args[part.get_slice("=", 0)] = part.get_slice("=", 1).uri_decode()
	var ours: bool = args.get("state", "") == _state  # başka sayfaların istekleri yok sayılır
	var body: String = "<!doctype html><meta charset=utf-8><title>Nükleer Savaşı</title><body style='font:24px sans-serif;text-align:center;margin-top:20vh'>%s" % ("Oyuna dönebilirsin, bu sekmeyi kapat." if ours else "Geçersiz istek.")
	_peer.put_data(("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [body.to_utf8_buffer().size(), body]).to_utf8_buffer())
	_peer = null
	if not ours:
		return
	var redirect: String = _redirect()
	_stop_server()
	if not args.has("code"):
		_set_status("Giriş iptal edildi.")
		return
	_set_status("Giriş yapılıyor...")
	var r: Dictionary = await _http(token_url, HTTPClient.METHOD_POST, _query({"client_id": desktop_id, "client_secret": desktop_secret, "code": args["code"],
		"code_verifier": _verifier, "grant_type": "authorization_code", "redirect_uri": redirect}).to_utf8_buffer(), "application/x-www-form-urlencoded")
	if r["data"] is Dictionary and r["data"].has("access_token"):
		_got_token(r["data"]["access_token"])
	else:
		_set_status("Giriş yapılamadı.")


func _got_token(token: String) -> void:
	_token = token
	_set_status("İlerlemen alınıyor...")
	var me: Dictionary = await _http(api_url + "/oauth2/v3/userinfo")
	if not me["data"] is Dictionary or not me["data"].has("sub"):
		_token = ""
		_set_status("Giriş yapılamadı.")
		return
	user_name = str(me["data"].get("given_name", me["data"].get("name", "Oyuncu"))).left(16)
	var found: Dictionary = await _http(api_url + "/drive/v3/files?spaces=appDataFolder&fields=files(id)&orderBy=modifiedTime%20desc&q=" + ("name='%s'" % FILE_NAME).uri_encode())
	if not found["data"] is Dictionary or not found["data"].has("files"):  # izin verilmediyse yalnız ad kullanılır
		signed_in = false
		_token = ""
		_set_status("Google Drive izni verilmedi, ilerleme saklanamıyor. Yeniden girip izin ver.")
		return
	if not (found["data"]["files"] as Array).is_empty():
		_file_id = str(found["data"]["files"][0]["id"])
		var save: Dictionary = await _http("%s/drive/v3/files/%s?alt=media" % [api_url, _file_id])
		if save["code"] != 200:  # okunamayan kaydın üstüne yazma
			_token = ""
			_set_status("İnternetteki kayıt okunamadı, yeniden dene.")
			return
		if save["data"] is Dictionary:
			GameData.merge_cloud(save["data"])
	else:
		GameData.player_name = user_name
	signed_in = true
	_set_status("Giriş yapıldı: %s" % user_name)
	GameData.save_game()
	_save_in = 0.1


func _upload() -> void:
	_uploading = true
	var mark: String = "nukleer%d" % randi()
	var meta: Dictionary = {"name": FILE_NAME}
	if _file_id == "":
		meta["parents"] = ["appDataFolder"]
	var body: String = "--%s\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n%s\r\n--%s\r\nContent-Type: application/json\r\n\r\n%s\r\n--%s--" % [mark, JSON.stringify(meta), mark, JSON.stringify(GameData.to_dict()), mark]
	var r: Dictionary = await _http("%s/upload/drive/v3/files%s?uploadType=multipart&fields=id" % [api_url, "/" + _file_id if _file_id != "" else ""],
		HTTPClient.METHOD_PATCH if _file_id != "" else HTTPClient.METHOD_POST, body.to_utf8_buffer(), "multipart/related; boundary=" + mark)
	_uploading = false
	if r["code"] == 200 and r["data"] is Dictionary:
		_file_id = str(r["data"].get("id", _file_id))
	elif r["code"] == 401:  # izin bir saat sürer
		signed_in = false
		_token = ""
		_set_status("Google oturumu bitti. İlerlemen bu cihazda; internete saklamak için yeniden gir.")
	elif signed_in:
		_save_in = 60.0


func _http(url: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, body: PackedByteArray = PackedByteArray(), type: String = "") -> Dictionary:
	var h: HTTPRequest = HTTPRequest.new()
	h.timeout = 20.0
	add_child(h)
	var headers: PackedStringArray = []
	if _token != "":
		headers.append("Authorization: Bearer " + _token)
	if type != "":
		headers.append("Content-Type: " + type)
	if h.request_raw(url, headers, method, body) != OK:
		h.queue_free()
		return {"code": 0, "data": null}
	var r: Array = await h.request_completed
	h.queue_free()
	return {"code": r[1], "data": JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8()) if r[3].size() > 0 else null}
