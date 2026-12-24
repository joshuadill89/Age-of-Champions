extends Node2D
class_name CaptiveCage
## A champion held in an enemy camp (campaign level 7, D-071): a picture of the champion behind bars. When the camp is cleared
## the cage goes and the champion joins the player (CampaignLevel). It can't be tapped, hit or walked into.

const SIZE := 1.4

var champion_class: int = 0

func setup(cls: int) -> void:
	champion_class = cls
	name = "CaptiveCage"
	add_to_group("captive_cages")
	set_notify_local_transform(true)
	add_child(HQArt.sprite("cage_back", SIZE))
	var who := UnitSpriteView.new()
	add_child(who)
	who.setup(Champion.class_name_from_enum(cls).to_lower())
	who.position = Vector2(0, 5)
	add_child(HQArt.sprite("cage", SIZE))

func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		z_index = HQArt.depth(position.y)
