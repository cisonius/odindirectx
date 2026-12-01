package graphics

full_screen_image_texture: Texture //global fullscreen texture

FullScreenImage::struct{
	background, foreground: Rect2D,
}

fullScreenImageLayout::proc(image_width, image_height, screen_width, screen_height: f32) -> FullScreenImage{
	if image_width <= 0 || image_height <= 0 || screen_width <= 0 || screen_height <= 0 {
		return {}
	}
	fit_scale := min(screen_width / image_width, screen_height / image_height)
	cover_scale := max(screen_width / image_width, screen_height / image_height)
	foreground_width := image_width * fit_scale
	foreground_height := image_height * fit_scale
	background_width := image_width * cover_scale
	background_height := image_height * cover_scale
	return FullScreenImage{
		background = {
			x = (screen_width - background_width) * 0.5,
			y = (screen_height - background_height) * 0.5,
			width = background_width,
			height = background_height,
			color = {0.35, 0.35, 0.35, 1},
		},
		foreground = {
			x = (screen_width - foreground_width) * 0.5,
			y = (screen_height - foreground_height) * 0.5,
			width = foreground_width,
			height = foreground_height,
			color = {1, 1, 1, 1},
		},
	}
}

drawFullScreenImage::proc(renderer: ^Renderer, image: Texture){
	if image.resource == nil || image.width == 0 || image.height == 0 {
		return
	}
	layout := fullScreenImageLayout( f32(image.width), f32(image.height), LOGICAL_SIZE[0], LOGICAL_SIZE[1])
	queueTexturedRect(renderer, image, layout.background)
	queueTexturedRect(renderer, image, layout.foreground)
}
