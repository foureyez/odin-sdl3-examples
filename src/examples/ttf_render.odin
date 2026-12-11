package examples

import "core:log"
import sdl "vendor:sdl3"
import "vendor:sdl3/ttf"

FONT :: "fonts/Inter-VariableFont_opsz,wght.ttf"

// Renders text with SDL_ttf. Uses the SDL 2D renderer instead of the GPU API, so it creates its own window instead
// of using the one in `ctx` (a window can't be claimed by both a GPU device and a renderer).
ttf_render :: proc() {
	if !ttf.Init() {
		log.panicf("unable to initialize sdl_ttf, error: %s", sdl.GetError())
	}
	defer ttf.Quit()

	window := sdl.CreateWindow("sdl demo", 640, 480, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	defer sdl.DestroyWindow(window)

	renderer := sdl.CreateRenderer(window, nil)
	defer sdl.DestroyRenderer(renderer)

	engine := ttf.CreateRendererTextEngine(renderer)
	defer ttf.DestroyRendererTextEngine(engine)

	// Point sizes are in logical pixels, so scale them up on high density displays to keep the text sharp
	scale := sdl.GetWindowDisplayScale(window)
	font := ttf.OpenFont(asset_cpath(FONT), 24 * scale)
	if font == nil {
		log.panicf("unable to open font: %s, error: %s", FONT, sdl.GetError())
	}
	defer ttf.CloseFont(font)

	TEXT1 :: string("Hello from SDL_ttf")
	text1 := ttf.CreateText(engine, font, raw_data(TEXT1), len(TEXT1))
	defer ttf.DestroyText(text1)
	ttf.SetTextColor(text1, 20, 20, 20, sdl.ALPHA_OPAQUE)

	TEXT2 :: string("Text is shaped once and drawn every frame")
	text2 := ttf.CreateText(engine, font, raw_data(TEXT2), len(TEXT2))
	defer ttf.DestroyText(text2)
	ttf.SetTextColorFloat(text2, 0.2, 0.4, 0.8, sdl.ALPHA_OPAQUE_FLOAT)

	MARGIN :: 20
	for handle_events() {
		sdl.SetRenderDrawColor(renderer, 255, 255, 255, 255)
		sdl.RenderClear(renderer)
		ttf.DrawRendererText(text1, MARGIN * scale, MARGIN * scale)
		ttf.DrawRendererText(text2, MARGIN * scale, MARGIN * scale + f32(ttf.GetFontLineSkip(font)))
		sdl.RenderPresent(renderer)
	}
}
