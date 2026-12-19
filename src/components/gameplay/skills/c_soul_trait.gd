class_name C_SoulTrait
extends Component
## Возможность души, отключённая внутри тела. [[Захват тела]]
## O_SoulTraits восстанавливает её из component_resources сцены после пересадки.


## Эффект «Бесплотности» в левой части HUD (UI_HudEffects): ключ перевода и значок; пустой ключ — не показывать.
@export var effect_key: StringName = &""
@export var effect_icon: Texture2D
