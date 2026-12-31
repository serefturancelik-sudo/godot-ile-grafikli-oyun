extends Node
## Olay yolu (Observer deseni). Oyun mantığı arayüzü tanımaz, sadece sinyal yayar.

signal kill_feed(killer: String, killer_team: int, weapon: String, victim: String, victim_team: int)
signal chat(sender: String, text: String, color: Color)
signal banner(text: String, sub: String, color: Color, seconds: float)
signal hit_confirmed(killed: bool)
signal player_hurt(amount: float)
signal shake(strength: float, seconds: float)
signal flash(color: Color, seconds: float)
# Oyuncunun yaptıkları (başarımlar dinler)
signal player_kill(weapon: String, headshot: bool, sliding: bool)
signal player_died
signal player_slid
signal player_door_slide
signal player_sheltered
signal player_bomb(id: StringName)
signal match_finished(result: String, map: int, level: int, online: bool)
