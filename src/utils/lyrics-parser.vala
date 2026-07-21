namespace G4 {
    public struct LyricLine {
        public uint64 time_ms;
        public string text;
    }

    public class LyricParser : Object {
        public static string? parse_uslt_frame (uint8[] data) {
            if (data.length < 10) return null;
            if (data[0] != 'U' || data[1] != 'S' || data[2] != 'L' || data[3] != 'T') return null;

            int pos = 10;
            if (pos >= data.length) return null;

            uint8 encoding = data[pos];
            pos++; // now at 11

            // Skip 3 bytes language
            pos += 3;
            if (pos >= data.length) return null;

            // Find content descriptor null terminator
            if (encoding == 0x00 || encoding == 0x03) {
                // Null-terminated string (single 0 byte)
                while (pos < data.length && data[pos] != 0) {
                    pos++;
                }
                pos++; // skip null terminator
            } else if (encoding == 0x01 || encoding == 0x02) {
                // Double null-terminated UTF-16 string (two 0 bytes, aligned to 2 bytes)
                while (pos + 1 < data.length && (data[pos] != 0 || data[pos + 1] != 0)) {
                    pos += 2;
                }
                pos += 2; // skip both null terminators
            }

            if (pos >= data.length) return null;

            // Extract the remaining bytes
            var lyrics_bytes = data[pos:data.length];
            if (lyrics_bytes.length == 0) return null;

            // Convert to UTF-8 based on encoding
            if (encoding == 0x03 || encoding == 0x00) {
                var term_bytes = new uint8[lyrics_bytes.length + 1];
                Memory.copy (term_bytes, lyrics_bytes, lyrics_bytes.length);
                term_bytes[lyrics_bytes.length] = 0;
                return (string) term_bytes;
            } else if (encoding == 0x01 || encoding == 0x02) {
                try {
                    string from_charset = "UTF-16LE";
                    if (lyrics_bytes.length >= 2 && lyrics_bytes[0] == 0xfe && lyrics_bytes[1] == 0xff) {
                        from_charset = "UTF-16BE";
                    }

                    size_t read_bytes, written_bytes;
                    var converted = GLib.convert ((string) lyrics_bytes, lyrics_bytes.length, "UTF-8", from_charset, out read_bytes, out written_bytes);
                    return converted;
                } catch (Error e) {
                    critical ("Failed to convert UTF-16 lyrics: %s\n", e.message);
                }
            }

            return null;
        }

        public static GenericArray<LyricLine?> parse_lyrics (string content) {
            var list = new GenericArray<LyricLine?> ();
            var trimmed_content = content.strip ();
            if (trimmed_content.length == 0) {
                return list;
            }

            bool has_timestamps = false;
            try {
                // Regex matches formats like [01:23.45] text or [01:23:45] text or [01:23] text
                var regex = new GLib.Regex ("^\\[(\\d+):(\\d+)(?:[\\.:](\\d+))?\\](.*)$");
                var lines = trimmed_content.split ("\n");

                foreach (var line in lines) {
                    var trimmed = line.strip ();
                    if (trimmed.length == 0) {
                        continue;
                    }

                    GLib.MatchInfo match;
                    if (regex.match (trimmed, 0, out match)) {
                        uint64 min = uint64.parse ((!)match.fetch (1));
                        uint64 sec = uint64.parse ((!)match.fetch (2));
                        uint64 ms = 0;

                        string ms_match = match.fetch (3) ?? "";
                        if (ms_match != "") {
                            uint64 val = uint64.parse (ms_match);
                            if (ms_match.length == 1) {
                                ms = val * 100;
                            } else if (ms_match.length == 2) {
                                ms = val * 10;
                            } else {
                                ms = val;
                            }
                        }

                        uint64 total_ms = (min * 60 * 1000) + (sec * 1000) + ms;
                        string? t = match.fetch (4);
                        string text = (t != null) ? (!)t : "";
                        text = text.strip ();

                        list.add (LyricLine () { time_ms = total_ms, text = text });
                        has_timestamps = true;
                    }
                }

                if (has_timestamps) {
                    // Sort chronologically
                    list.sort ((a, b) => {
                        var ta = ((!)a).time_ms;
                        var tb = ((!)b).time_ms;
                        if (ta < tb) {
                            return -1;
                        } else if (ta > tb) {
                            return 1;
                        } else {
                            return 0;
                        }
                    });
                } else {
                    // Fallback to unsynced lyrics: add all lines with time_ms = ~0
                    foreach (var line in lines) {
                        var trimmed = line.strip ();
                        // Skip common LRC header tags like [ti:Title], [ar:Artist], etc.
                        if (trimmed.has_prefix ("[") && trimmed.has_suffix ("]") && trimmed.index_of_char (':') > 0) {
                            continue;
                        }
                        if (trimmed.length > 0) {
                            list.add (LyricLine () { time_ms = ~0ULL, text = trimmed });
                        }
                    }
                }
            } catch (GLib.RegexError e) {
                critical ("Lyrics regex error: %s\n", e.message);
            }

            return list;
        }
    }
}
