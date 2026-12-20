extends Control
## 遊戲啟動入口：載入存檔並路由至對應場景。

func _ready() -> void:
	call_deferred("_boot")


func _boot() -> void:
	SceneRouter.go_to_initial_scene()
