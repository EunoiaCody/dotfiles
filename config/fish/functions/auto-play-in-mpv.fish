function auto-play-in-mpv
    set url (wl-paste)
    mpv --ytdl-raw-options='cookies-from-browser="firefox:~/.config/zen",extractor-args="youtube:player_client=mweb,tv,web_safari"' \
        --ytdl-format="bestvideo[height<=2160]+bestaudio/best" \
        $url
end
