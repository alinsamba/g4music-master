using G4;

void main () {
    var loader = new MusicLoader ();
    var stop_watch = new StopWatch ();

    // Create a playlist file with 2000 uris
    var file = File.new_for_path (Environment.get_home_dir () + "/test_music/playlist.m3u");

    var uris = new GenericArray<string> (2048);
    for (int i = 0; i < 2000; i++) {
        uris.add ("file://" + Environment.get_home_dir () + "/test_music/song_" + i.to_string () + ".mp3");
    }

    var playlists = new GenericArray<Playlist> (1);
    var list_files = new GenericArray<File> (1);
    list_files.add(file);

    var musics = new GenericArray<Music> (2048);

    // wait, I can't call private method load_playlists.
}
