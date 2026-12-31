class_name MouseLook
extends RefCounted
## Fareyle bakış. Tarayıcıya özgü üç sorunu çözer:
##  - Chrome fare kilitliyken arada bir yüzlerce piksellik hatalı hareket bildirir (süzülür),
##  - kilit yeni alındığında ilk hareketler imlecin eski yerinden hesaplanır (atlanır),
##  - kilit yokken fare menüye giderken kamera dönmemelidir (yok sayılır).

const SPIKE_MIN: float = 90.0
const SETTLE_SECONDS: float = 0.12

## Tarayıcı fareyi kilitlemeye hiç izin vermiyorsa (bazı gömülü sayfalar) kilitsiz bakışa geçilir.
var free_mode: bool = false
var web: bool = OS.has_feature("web")
var _usual: float = 12.0
var _settle: float = 0.0
var _locked: bool = false


## Fare takip edilmiyor: oyuncunun ekrana tıklaması bekleniyor.
func waiting() -> bool:
	return web and not _locked and not free_mode


## Kilit az önce kaybolduysa true döner (oyuncu tarayıcıda Esc'e bastı).
func update(delta: float, locked: bool) -> bool:
	var lost: bool = web and _locked and not locked
	if locked and not _locked:
		_settle = SETTLE_SECONDS
		_usual = 12.0
	_locked = locked
	_settle -= delta
	return lost


func moved(p: Player, relative: Vector2) -> void:
	if web:
		if waiting():
			return
		if _locked and _settle > 0.0:
			return
		if is_spike(relative.length()):
			return
	p.look(relative.limit_length(300.0))


## Alışılmış hareketin çok üstünde, tek başına gelen olay hatadır. Gerçek hızlı dönüşte
## alışılmış değer de hızla yükseldiği için sonraki olaylar geçer.
func is_spike(length: float) -> bool:
	var spike: bool = length > SPIKE_MIN and length > _usual * 5.0
	_usual = lerpf(_usual, minf(length, _usual * 4.0 + 20.0), 0.35)
	return spike
