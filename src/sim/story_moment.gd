class_name StoryMoment
extends RefCounted
## One moment of the story told while playing: a title and its pages.

var id: String = ""
var title: String = ""
var pages: Array[String] = []
## Pages told instead when the debt with the Shen is already paid. Empty
## for the moments that do not change with it.
var pages_paid: Array[String] = []


## The pages with the names written in. [param names] goes from a key to
## its text: "{key}" is replaced as written, and "{Key}" with a capital.
func pages_for(names: Dictionary[String, String], paid: bool = false) -> Array[String]:
	var told: Array[String] = []
	for page in (pages_paid if paid and not pages_paid.is_empty() else pages):
		var text := page
		for key: String in names:
			var value := names[key]
			text = text.replace("{%s}" % key, value)
			text = text.replace("{%s}" % (key.left(1).to_upper() + key.substr(1)), value.left(1).to_upper() + value.substr(1))
		told.append(text)
	return told
