#include <gio/gio.h>
#include <glib.h>
#include <stdio.h>
#include <stdlib.h>

int main() {
    g_print("Perf test for I/O blocking\n");
    GFile *file = g_file_new_for_path("/app/test_perf_dir/test.m3u");

    // We simulate `add_music_file`
    gint64 start_time = g_get_monotonic_time();
    for (int i = 0; i < 5000; i++) {
        char path[256];
        sprintf(path, "/app/test_perf_dir/song_%d.mp3", i);
        GFile *f = g_file_new_for_path(path);
        GError *err = NULL;
        GFileInfo *info = g_file_query_info(f, G_FILE_ATTRIBUTE_TIME_MODIFIED, G_FILE_QUERY_INFO_NONE, NULL, &err);
        if (info) {
            g_object_unref(info);
        } else if (err) {
            g_error_free(err);
        }
        g_object_unref(f);
    }
    gint64 end_time = g_get_monotonic_time();
    g_print("add_music_file inside loop took %lld ms\n", (end_time - start_time) / 1000);

    // Wait, the optimization is different.
    // The issue says: Unnecessary Array Iteration to Extract Array
    // "Adding music files to a playlist inside a loop. The add_music_file internally uses file.query_info which is a blocking I/O call. Since this iterates over all URIs in a playlist file, it causes an N+1 blocking I/O issue."
    return 0;
}
