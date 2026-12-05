class_name Flavour
extends RefCounted
## Flavour lines added under some popups (Game.popup): mood only, no rule.
## French only; picked from the popup's own text, so the rules' dice (Game.rng) are untouched
## and every online client shows the same line.

const PHRASES := {
	"battle": [
		"Les bannières se relèvent dans la fumée.",
		"Le fracas des armes résonne encore dans la vallée.",
		"On comptera les morts à la tombée du jour.",
		"Les chroniqueurs de la Curie en noircissent déjà leurs registres.",
	],
	"conquest": [
		"Les cloches de la ville sonnent pour un nouveau maître.",
		"Les clés de la cité changent de mains.",
		"Le peuple observe, prudent, les nouvelles couleurs sur les remparts.",
		"Un pas de plus vers le trône vacant d'Almyr.",
	],
	"duel": [
		"Le cercle des témoins se referme en silence.",
		"Les soathairs chanteront ce combat.",
		"Le sang du Champion coule-t-il dans ces veines ?",
	],
	"influence": [
		"Les promesses se murmurent à l'abri des tentures.",
		"Une poignée de main, un sceau de cire, une dette nouvelle.",
		"À la cour, chacun compte ses amis.",
	],
}


## A line for this kind of popup ("" if none), chosen from its text.
static func pick(kind: String, seed_text: String) -> String:
	var list: Array = PHRASES.get(kind, [])
	if list.is_empty():
		return ""
	return list[posmod(seed_text.hash(), list.size())]
