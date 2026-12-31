#!/bin/zsh
# Tests the built app's widgets on this desktop, then puts the saved settings back. The pointer is not touched.
cd "${0:A:h}/.."
B=$(mktemp); defaults export com.studionine.nubloo $B
build/Nubloo.app/Contents/MacOS/Nubloo --try; R=$?
defaults delete com.studionine.nubloo; defaults import com.studionine.nubloo $B; rm $B; exit $R
