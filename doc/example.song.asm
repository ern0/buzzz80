        db SET_DELAY + 100
        db rest

        db SET_DELAY + 1
        db c4 + stac0
        db e4 + stac0
        db g4 + stac0
        db g4 + stac0
        db SET_DELAY + 60
        db rest

        db SET_DELAY + 1
        db c4 + stac0
        db e4 + stac0
        db g4 + stac0
        db g4 + stac0
        db SET_DELAY + 15
        db rest
        db MUSIC_LOOP, ((3 -2) * 16) + (7 -1)

        db SET_DELAY + 1
        db c4 + stac0
        db e4 + stac0
        db a4 + stac0
        db a4 + stac0
        db SET_DELAY + 60
        db rest
        db MUSIC_LOOP, ((2 -2) * 16) + (7 -1)

        db SET_DELAY + 1
        db c4 + stac0
        db e4 + stac0
        db b4 + stac0
        db b4 + stac0
        db SET_DELAY + 60
        db rest

        db SET_DELAY + 1
        db c4 + stac0
        db e4 + stac0
        db g4 + stac0
        db g4 + stac0
        db SET_DELAY + 60
        db rest

        db SET_DELAY + 2
        db c4 + stac0
        db a4 + stac0
        db e4 + stac0
        db a4 + stac0
        db MUSIC_LOOP, ((8 -2) * 16) + (5 -1)

        db SET_DELAY + 60
        db rest

        db MUSIC_END
