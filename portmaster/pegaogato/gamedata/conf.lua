function love.conf(t)
  t.identity = "pegaogato"
  t.version = "11.5"
  t.window.title = "Pega o Gato!"
  t.window.width, t.window.height = 1280, 720
  t.window.fullscreen = os.getenv("PEGA_JANELA") == nil
  t.window.fullscreentype = "desktop"
  t.window.vsync = 1
  t.window.msaa = 2
  t.modules.physics = false
  t.modules.video = false
end
