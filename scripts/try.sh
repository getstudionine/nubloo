#!/bin/zsh
# Tests the built app's widgets on this desktop, then puts the saved settings back. The pointer is not touched.
cd "${0:A:h}/.."
B=$(mktemp); defaults export com.studionine.drift $B
build/Drift.app/Contents/MacOS/Drift --try; R=$?
defaults delete com.studionine.drift; defaults import com.studionine.drift $B; rm $B; exit $R
