# Local voice comparison

Run from this directory. Use a new private directory for synthetic fixtures. These tests write audio files using installed Samantha and Lesya voices, without playing them. They never open the microphone. Only the separate, interactive record command does that.

    umask 077
    d=$(mktemp -d)
    sh run.sh fixtures "$d"
    sh run.sh score "$d/dev" > "$d/baseline"
    sh run.sh score "$d/dev" > "$d/candidate"
    sh run.sh report "$d/candidate" "$d/baseline"
    sh run.sh playback /path/to/check.sh/logs

Keep dev for tuning and repeat the paired comparison on eval for acceptance. Retain the same WAVs. A changed digest or missing case invalidates the pair. RESULT rows contain local transcripts. Never commit them. Use a separate directory with phrases.txt and optional consented recordings for natural speech. The score step only tries installed Apple locales and the existing Whisper model. Compare raw decoder output before Buddy's silence and action guards. No commands execute.

Report first inference per setup separately from subsequent calls. A shared decoder may already be warm. For true process cold starts use a new run and include the printed model load time. Harness peak RSS excludes external speech services. The playback report uses the first clip and warm clips from a separate muted app run. Review audio and expected action manually in isolation. Add boolean wrongAction to reviewed RESULT rows only. No reviewed actions means no action accuracy claim. A single example cannot establish a p95 trend.

## Initial synthetic baseline on macOS 26.7.3

Eight cases per split, including silence and seeded noise. On development phrases, the English and Ukrainian Apple passes took about 70 and 60 ms typically. Raw Whisper took about 670 ms after loading and returned “Thank you” on silence. With static hints it also invented a subtitle credit on noise. Both Whisper passes missed the mixed name in the synthetic Ukrainian prompt. Check the rendering of borrowed names with human speech before drawing conclusions. Keep the existing engine. No extra model downloads or microphone recordings are needed to reproduce the harness.
