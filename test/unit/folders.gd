class_name TestFolders
extends RefCounted
## Test helper: empties a folder of files and of the folders inside it, such
## as the save slots.


static func clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file_name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file_name)
	for dir_name in DirAccess.get_directories_at(folder):
		clear(folder + dir_name + "/")
		DirAccess.remove_absolute(folder + dir_name)
