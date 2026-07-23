public class Music : Object {
    public string uri;
    public string title;
    public int64 time;
    public Music(string uri, string title, int64 time) {
        this.uri = uri;
        this.title = title;
        this.time = time;
    }
}
public class StopWatch {
    private int64 _start_time;
    public StopWatch() {
        _start_time = get_real_time();
    }
    public int64 lap() {
        var now = get_real_time();
        var lap = now - _start_time;
        _start_time = now;
        return lap;
    }
}
void main() {
    var stop_watch = new StopWatch();

    var musics = new GenericArray<Music>(5000);
    for (int i = 0; i < 5000; i++) {
        musics.add(new Music("file:///app/test_perf_dir/song_" + i.to_string() + ".mp3", "Song", i));
    }

    print("Initial setup took %lld ms\n", stop_watch.lap() / 1000);

    // Simulate original load_playlists behavior: N+1 query_info
    for (int i = 0; i < 5000; i++) {
        var uri = "file:///app/test_perf_dir/song_" + i.to_string() + ".mp3";
        var file = File.new_for_uri(uri);
        try {
            var info = file.query_info(FileAttribute.TIME_MODIFIED, FileQueryInfoFlags.NONE);
        } catch (Error e) {}
    }

    print("Original query_info loop took %lld ms\n", stop_watch.lap() / 1000);

    // Simulate optimized behavior: HashTable lookup
    var map = new HashTable<string, Music>(str_hash, str_equal);
    for (int i = 0; i < musics.length; i++) {
        unowned var m = musics[i];
        map.insert(m.uri, m);
    }

    for (int i = 0; i < 5000; i++) {
        var uri = "file:///app/test_perf_dir/song_" + i.to_string() + ".mp3";
        unowned var m = map.lookup(uri);
        if (m == null) {
            // query_info
        }
    }

    print("Optimized loop took %lld ms\n", stop_watch.lap() / 1000);
}
