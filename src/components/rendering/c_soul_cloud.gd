class_name C_SoulCloud
extends Component
## Подключает облик души к телу и распаду. [[Захват тела#Облик души вне тела]]

@export var root_path: NodePath = ^"SoulCloud"
@export var unfold_seconds := 1.2
@export_range(0.0, 1.0, 0.01) var exit_inertia := 0.2

var applied := -1
var unfold := 1.0
