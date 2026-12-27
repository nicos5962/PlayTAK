# PlayTAK

Lyrion Music Server plugin: play TAK (Tom's lossless Audio Kompressor) files, alone or through cue sheets.

- Tags: the APEv2 tag of the file (read by the plugin), else the tags ffprobe finds (ID3), mapped like Monkey's Audio files.
- Length and audio properties: `ffprobe` (exact sample count).
- Playback: decoded by `ffmpeg` to FLAC (or PCM / MP3), with start and end times, so cue sheet tracks and seeking work.

Needs `ffmpeg` and `ffprobe` with the TAK decoder in the server's PATH.

## Changelog

### 27.0.1
- Short description: "Add support for Tom's lossless Audio Kompressor (TAK) files".

- 27.0.0: rewritten from scratch, minimal: no disc-tag heuristics, no album id from Discogs tags (the cue sheet or the
  file's own ALBUM_EXTID tag carries it), APEv2 reader of its own, `-to` end time for cue sheet tracks.
