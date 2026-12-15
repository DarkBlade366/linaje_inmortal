extends GutTest
## Each person's own face for their portrait: taken once from their 3D figure
## when the pack of looks is here, kept on disk, and read from there.

const FOLDER := "user://prueba_faces/"

var faces: FacePhotos


func before_each() -> void:
	_clear()
	faces = FacePhotos.new()
	faces.cache_dir = FOLDER
	add_child_autofree(faces)


func after_all() -> void:
	_clear()


func _clear() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		for f in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER + f)
		DirAccess.remove_absolute(FOLDER)


func _keep(look: Dictionary, colour: Color) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var picture := Image.create(FacePhotos.SIDE, FacePhotos.SIDE, false, Image.FORMAT_RGBA8)
	picture.fill(colour)
	picture.save_png(FOLDER + FacePhotos.key_of(look) + ".png")


func test_the_same_look_gives_the_same_key_in_any_order() -> void:
	var one := {"body": "hombre", "pieces": ["a", "b"], "skin": 0.4}
	var other := {"skin": 0.4, "pieces": ["a", "b"], "body": "hombre"}
	assert_eq(FacePhotos.key_of(one), FacePhotos.key_of(other))
	assert_ne(FacePhotos.key_of(one), FacePhotos.key_of({"body": "mujer", "pieces": ["a", "b"], "skin": 0.4}))


func test_without_the_pack_there_is_no_photo_and_nothing_waits() -> void:
	assert_null(faces.photo({"body": "hombre", "pieces": []}))
	assert_eq(faces.waiting(), 0, "nothing can be taken without the pack")


func test_no_look_no_photo() -> void:
	faces.pack = "/somewhere"
	assert_null(faces.photo({}))
	assert_eq(faces.waiting(), 0)


func test_a_photo_kept_on_disk_is_read_and_kept_in_memory() -> void:
	var look := {"body": "mujer", "pieces": ["x"]}
	_keep(look, Color.RED)
	var photo := faces.photo(look)
	assert_not_null(photo)
	assert_eq(photo.get_width(), FacePhotos.SIDE)
	assert_same(faces.photo(look), photo, "read once")
	assert_eq(faces.shots, 0, "nothing had to be taken")


func test_with_the_pack_a_missing_photo_is_asked_for_once() -> void:
	faces.pack = "/no/such/pack"
	faces.set_process(false)
	var look := {"body": "hombre", "pieces": []}
	assert_null(faces.photo(look), "not taken yet")
	faces.photo(look)
	assert_eq(faces.waiting(), 1, "asked for once, however often it is shown")


func test_the_cut_is_round_with_the_corners_clear() -> void:
	var picture := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	picture.fill(Color.WHITE)
	FacePhotos.cut_round(picture)
	assert_almost_eq(picture.get_pixel(0, 0).a, 0.0, 0.01, "a corner")
	assert_almost_eq(picture.get_pixel(32, 32).a, 1.0, 0.01, "the middle")
	assert_almost_eq(picture.get_pixel(32, 1).a, 1.0, 0.35, "the top edge, inside the circle")


func test_a_disc_shows_the_face_in_place_of_its_icon_and_back() -> void:
	var disc := IconDisc.new("adults", "", 64.0)
	add_child_autofree(disc)
	var look := {"body": "mujer", "pieces": ["y"]}
	_keep(look, Color.BLUE)
	disc.face = faces.photo(look)
	assert_eq(disc.icon_view.name, "Face")
	assert_same(disc.icon_view.texture, disc.face)
	disc.face = null
	assert_eq(disc.icon_view.texture, GameIcons.texture("adults"), "the group's bust again")
