#!/bin/bash

tail -n +1 \
	*.sh \
	player/makefile.mk \
	player/src/*asm \
	player/util/*
