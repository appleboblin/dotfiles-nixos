#!/bin/sh
# Reads the existing library into beets' database. Changes no music: index.yaml turns
# moving, copying and tag writing off, -A skips matching, -P turns the cover plugins off.
# Run it with /music mounted read-only as well.
exec beet -c /config/index.yaml -P fetchart,embedart import -q -i -A /music
