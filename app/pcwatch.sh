#!/bin/sh
# The phone's video chip crashes the web engine on live camera video, so it is decoded in software.
# (A script because the OpenStore review does not allow "env" in the desktop file.)
export QTWEBENGINE_CHROMIUM_FLAGS="--enable-gpu-rasterization --enable-features=OverlayScrollbar --disable-accelerated-video-decode --disable-features=MojoVideoDecoder,WebAuth,WebAuthentication"
exec qmlscene qml/Main.qml
