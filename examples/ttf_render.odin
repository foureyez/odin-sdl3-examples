package examples

import "core:log"
import sdl "vendor:sdl3"
import "vendor:sdl3/ttf"

// FONT_PATH :: "assets/fonts/Inter-VariableFont_opsz,wght.ttf"
FONT_PATH :: "assets/fonts/SF-Pro.ttf"

// Standalone example using the SDL 2D renderer instead of the GPU API, so it creates its own window
// rather than using the one in `ctx` (a window can't be claimed by both a GPU device and a renderer).
ttf_render :: proc() {
	if !ttf.Init() {
		log.errorf("unable to initialize sdl_ttf, error: %s", sdl.GetError())
		return
	}
	defer ttf.Quit()

	window := sdl.CreateWindow("text", 640, 480, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	defer sdl.DestroyWindow(window)

	renderer := sdl.CreateRenderer(window, nil)
	defer sdl.DestroyRenderer(renderer)

	engine := ttf.CreateRendererTextEngine(renderer)
	defer ttf.DestroyRendererTextEngine(engine)

	font := ttf.OpenFont(FONT_PATH, 13 * sdl.GetWindowDisplayScale(window))
	if font == nil {
		log.errorf("unable to open font: %s, error: %s", FONT_PATH, sdl.GetError())
		return
	}
	defer ttf.CloseFont(font)

	TEXT1 :: string("Testing")
	text1 := ttf.CreateText(engine, font, raw_data(TEXT1), len(TEXT1))
	defer ttf.DestroyText(text1)
	ttf.SetTextColorFloat(text1, 0, 0, 0, sdl.ALPHA_OPAQUE_FLOAT)

	TEXT2 :: string("Bold move")
	text2 := ttf.CreateText(engine, font, raw_data(TEXT2), len(TEXT2))
	defer ttf.DestroyText(text2)
	ttf.SetTextColor(text2, 0, 0, 0, sdl.ALPHA_OPAQUE)

	for handle_events() {
		sdl.SetRenderDrawColor(renderer, 255, 255, 255, 255)
		sdl.RenderClear(renderer)
		ttf.DrawRendererText(text1, 0, 0)
		ttf.DrawRendererText(text2, 0, 30)
		sdl.RenderPresent(renderer)
	}
}
