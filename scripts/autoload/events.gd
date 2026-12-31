extends Node
## Olay yolu (Observer deseni). Oyun mantığı arayüzü tanımaz, sadece sinyal yayar.

signal kill_feed(killer: String, killer_team: int, weapon: String, victim: String, victim_team: int)
signal chat(sender: String, text: String, color: Color)
signal banner(text: String, sub: String, color: Color, seconds: float)
signal hit_confirmed(killed: bool)
signal player_hurt(amount: float)
signal shake(strength: float, seconds: float)
signal flash(color: Color, seconds: float)
