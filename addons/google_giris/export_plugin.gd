@tool
extends EditorExportPlugin


func _get_name() -> String:
	return "GoogleGiris"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return ["google_giris/GoogleGiris.aar"]


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return ["com.google.android.gms:play-services-auth:21.4.0"]
