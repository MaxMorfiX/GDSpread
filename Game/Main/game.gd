extends Node2D

class_name GameManager

enum State {PLAYER_MOVE, EXPLOSIONS}
var state: State = State.PLAYER_MOVE

#const Player = preload('res://Game/player.gd')
var players : Array[Player] = []
var curr_player: int = 0

var curr_turn : int = 0
var game_ended: bool = false

var paused: bool = false

#const Cell = preload('res://Game/Cell/cell.tscn')
var cells: Array[Cell]

var curr_game_state: GameData
var last_game_state: GameData

@onready var flying_blocks_container : Node2D = get_node('FlyingBlocksContainer')
@onready var pause_menu : Control = get_node('CanvasLayer/PauseMenu')
@onready var leaderboard: Leaderboard = get_node('CanvasLayer/LeaderboardCenterContainer')
@onready var tutorial: Tutorial = get_node('CanvasLayer/HintCenterContainer')


func _ready() -> void:
	
	##I do it because godot doesn't сopy players own objects
	#for player in GameSettings.players:
		#var ai: AI = null
		#if player.is_ai: ai = player.ai
		#players.append(Player.new(player.color, ai))
	players = GameSettings.players.duplicate()
	
	players.shuffle()
	
	cells = get_node('Map').generate_map()
	get_node('BackgroundCanvas/Background').self_modulate = saturate_player_color(players[curr_player].color)
	
	leaderboard.load_players(players)
	leaderboard.resize_background_properly()
	
	if GameSettings.resume_unfinished_game:
		GameSettings.resume_unfinished_game = false
		var loaded_dict: Dictionary = GamesaveManager.load_dict()
		load_game_state_from_dict(loaded_dict.game_state)
	
	save_game_state()
	last_game_state = curr_game_state
	GamesaveManager.save_game(get_data())
	
	handle_ai_move()

func _input(ev: InputEvent) -> void:
	
	if !OS.is_debug_build(): return
	
	if ev is InputEventKey and not ev.echo:
		match ev.keycode:
			KEY_1:
				curr_player = 0
			KEY_2:
				curr_player = 1
			KEY_3:
				curr_player = 2
	
func cell_clicked() -> void:
	state = State.EXPLOSIONS
	last_game_state = curr_game_state.duplicate_deep(0)
	
func _process(_delta: float) -> void:
	handle_players()
	
	if state != State.EXPLOSIONS: return
	
	if check_next_player(): next_player()
	else: tutorial.cell_exploded()

func check_next_player() -> bool:
	
	var game_node: GameManager = get_tree().current_scene
	
	return game_node.flying_blocks_container.get_children().size() == 0

func next_player() -> void:
	
	state = State.PLAYER_MOVE
	
	curr_player += 1
	
	if curr_player >= players.size():
		curr_player = 0
		curr_turn += 1
		
		if curr_turn == 1:
			tutorial.first_round_was_played()
	
	if !players[curr_player].is_active:
		next_player()
		
	if GameSettings.gamemode == GameSettings.GAMEMODE.BLOCKED_CELLS:
		if !check_can_player_place_a_block(curr_player):
			next_player()
	
	save_game_state()
	GamesaveManager.save_game(get_data())
	
	var bg: TextureRect = get_tree().current_scene.get_node('BackgroundCanvas/Background')
	
	var color: Color = players[curr_player].color
	color = saturate_player_color(color)
	var bg_tween: Tween = get_tree().create_tween()
	bg_tween.tween_property(bg, 'self_modulate', color, 0.5)
	
	tutorial.next_player_started()
	
	handle_ai_move()

func handle_ai_move() -> void:
	if players[curr_player].is_ai:
		var click_pos: int = players[curr_player].ai.your_turn(curr_game_state, curr_player)
		cells[click_pos].on_click()
		#cells[1].on_click()
		pass

func check_can_player_place_a_block(pId: int) -> bool:
	for cell in cells:
		if cell.is_blocked:
			continue
		if cell.player == pId:
			return true
		if cell.energy == 0:
			return true
	
	return false

func handle_players() -> void:
	
	update_player_leaderboard()
	
	#yes I know that this code is complex and shitty but I'm too lazy now to fix it for now
	#Yahoo it became more complex with this commit!
	
	if game_ended: return
	
	if curr_turn < 1: return
	
	#var blocks : Array[Node] = get_node('/root/MainGame/FlyingBlocksContainer').get_children()
	
	for pId in range(players.size()): #player dies if there're no his cells
		if players[pId].blocks_count == 0:
			
			players[pId].is_active = false
			
			leaderboard.die_player(pId)
			
	var players_active : int = 0
	var last_player : int = 0 #only used when some player won the game
	
	for pId in range(players.size()): #counting how many players are still alive
		
		var player: Player = players[pId]
		
#		print('player ' + str(pId) + ' is ' + str(player.is_active))
		
		if player.is_active:
			players_active += 1
			last_player = pId
			
#	print('players left: ' + str(players_active))
	
	if players_active < 2:
		
		game_ended = true
		GamesaveManager.save_game(get_data())
		%GameWinMenu.win_player(last_player)

func update_player_leaderboard() -> void:
	var cells_occupied: Array[int] = []
	var blocks_counts: Array[int] = []
	
	for player in players:
		cells_occupied.append(player.cells_occupied)
		blocks_counts.append(player.blocks_count)
	
	leaderboard.update_player_scores(cells_occupied, blocks_counts)

#region GAME STATE AND UNDO BUTTON MANAGING

func undo() -> void:
	
	curr_game_state = last_game_state.duplicate_deep(0)
	load_data(last_game_state)
	GamesaveManager.save_game(get_data())
	
	handle_ai_move()
	#TODO: create start_move() function and separate it from next_player()

func save_game_state() -> void:
	curr_game_state = get_data()
	
func load_game_state_from_dict(game_state: Dictionary) -> void:
	
	state = State.PLAYER_MOVE
	
	for child in flying_blocks_container.get_children():
		child.queue_free()
	
	#print('-----------------------------------------')
	#print(game_state)
	#print('loading players = ' + str(game_state.players))
	
	curr_player = game_state.curr_player
	curr_turn = game_state.curr_turn
	
	for i in range(game_state.players.size()):
		players[i] = Player.new(game_state.players[i].color)
	
	get_node('BackgroundCanvas/Background').self_modulate = saturate_player_color(players[curr_player].color)
	
	for i in range(cells.size()):
		
		var cell: Cell = cells[i]
		var dict: Dictionary = game_state.cells[i]
		
		cell.load_data_from_dict(dict)
	
	#curr_game_state = game_state
	#last_game_state = game_state
	
	#print(players_array_into_dictionary_array(players))
	#print_debug(players)
	
	leaderboard.load_players(players)
	
	#print(players)

func get_data() -> GameData:
	var data: GameData = GameData.new()
	
	data.curr_player = curr_player
	data.curr_turn = curr_turn
	data.players = players.duplicate_deep(0)
	data.cells = cells_array_into_data_array(cells)
	
	return data

func load_data(data: GameData) -> void:
	
	state = State.PLAYER_MOVE
	
	for child in flying_blocks_container.get_children():
		child.queue_free()
	
	curr_player = data.curr_player
	curr_turn = data.curr_turn
	players = data.players
	
	get_node('BackgroundCanvas/Background').self_modulate = saturate_player_color(players[curr_player].color)
	
	reset_player_scores()
	
	load_cells_data(data.cells)
	
	leaderboard.load_players(players)
	

func reset_player_scores() -> void:
	for player in players:
		player.blocks_count = 0
		player.cells_occupied = 0

func cells_array_into_data_array(cells_arr: Array[Cell]) -> Array[CellData]:
	var ret_arr: Array[CellData] = []
	
	for cell in cells_arr:
		ret_arr.push_back(cell.get_data())
	
	return ret_arr

func load_cells_data(cells_data_arr: Array[CellData]) -> void:

	for i in range(cells_data_arr.size()):
		cells[i].load_data(cells_data_arr[i])

#endregion

#region UI FUNCTIONS

func _toggle_pause() -> void:
	_set_paused(not paused)

func _set_paused(value: bool) -> void:
	paused = value
	get_tree().paused = paused
	pause_menu.visible = paused

func _restart_game() -> void:
	_set_paused(false)
	get_tree().reload_current_scene()

func _go_to_main_menu() -> void:
	_set_paused(false)
	get_tree().change_scene_to_file('res://Menus/MainMenu/MainMenu.tscn')

func hide_game_win_menu() -> void:
	%GameWinMenu.hide()
	%PauseButton.show()
	#%UndoButton.show()

func saturate_player_color(color: Color) -> Color:
	
	var col: Color = Color(color)
	
	col.s -= GameSettings.player_color_saturation_factor
	
	return col

#endregion
