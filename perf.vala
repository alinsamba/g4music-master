void main() {
    var stop_watch = new StopWatch();

    // Create lots of files to load
    var dir = File.new_for_path(Environment.get_home_dir() + "/test_perf_dir");
    try {
        dir.make_directory();
    } catch (Error e) {}

    var playlist_file = File.new_for_path(Environment.get_home_dir() + "/test_perf_dir/test.m3u");
    try {
        var dos = new DataOutputStream(playlist_file.replace(null, false, FileCreateFlags.NONE));
        dos.put_string("#EXTM3U\n");
        for (int i = 0; i < 5000; i++) {
            var f = File.new_for_path(Environment.get_home_dir() + "/test_perf_dir/song_" + i.to_string() + ".mp3");
            try {
                f.create(FileCreateFlags.NONE);
            } catch (Error e) {}
            dos.put_string("song_" + i.to_string() + ".mp3\n");
        }
    } catch (Error e) {
        print("Error: %s\n", e.message);
    }

    print("Files created in %lld ms\n", stop_watch.lap() / 1000);
}
