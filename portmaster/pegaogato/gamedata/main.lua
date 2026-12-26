-- Pega o Gato! Corrida na Marina (versão LÖVE 11.5)
local lg = love.graphics
local sin, cos, floor, ceil, abs, max, min, pi = math.sin, math.cos, math.floor, math.ceil, math.abs, math.max, math.min, math.pi
local TAU = pi * 2
local CAMD, LANE, CH = 5, 2.3, 18
local JUMPD, JUMPH = 7.5, 1.7
local FASES, MAXQUEDAS = 5, 5
local GAPMIN, GAPMAX = 1.1, 10
local W, H, SC, F, HOR, CAMY = 1067, 600, 1, 300, 186, 5

local function hex(s, a)
  return { tonumber(s:sub(2,3),16)/255, tonumber(s:sub(4,5),16)/255, tonumber(s:sub(6,7),16)/255, a or 1 }
end
local INK = hex("#2b1d3a")
local cache = {}
local function C(c, a)
  if type(c) == "string" then
    local k = cache[c]; if not k then k = hex(c); cache[c] = k end; c = k
  end
  lg.setColor(c[1], c[2], c[3], a or c[4])
end

---------------- formas ----------------
local function V(x, y) return { x = x, y = y } end
local function shape(pts, fill, lw, a)
  lw = lw or 2.5
  local f = {}
  for _, p in ipairs(pts) do
    local n = #f
    if n < 2 or abs(f[n-1]-p.x) > .05 or abs(f[n]-p.y) > .05 then f[n+1] = p.x; f[n+2] = p.y end
  end
  if #f >= 4 and abs(f[1]-f[#f-1]) <= .05 and abs(f[2]-f[#f]) <= .05 then f[#f] = nil; f[#f] = nil end
  if #f < 6 then return end
  C(fill, a)
  local ok, tris = pcall(love.math.triangulate, f)
  if ok then for _, t in ipairs(tris) do lg.polygon("fill", t) end end
  if lw > 0 then C(INK); lg.setLineWidth(lw); lg.setLineJoin("bevel"); lg.polygon("line", f) end
end
local function oval(x, y, rx, ry, fill, rot, lw, a)
  rx, ry = abs(rx), abs(ry); lw = lw or 2.5
  lg.push(); lg.translate(x, y); lg.rotate(rot or 0)
  C(fill, a); lg.ellipse("fill", 0, 0, rx, ry, 32)
  if lw > 0 then C(INK); lg.setLineWidth(lw); lg.ellipse("line", 0, 0, rx, ry, 32) end
  lg.pop()
end
-- linha grossa com pontas redondas
local function line(a, b, w, col, al)
  C(col, al); lg.setLineWidth(w); lg.line(a.x, a.y, b.x, b.y)
  if w > 2 then lg.circle("fill", a.x, a.y, w/2); lg.circle("fill", b.x, b.y, w/2) end
end
local function path(pts, w, col)
  local f = {}
  for i = 1, #pts do f[#f+1] = pts[i][1]; f[#f+1] = pts[i][2] end
  C(col); lg.setLineWidth(w); lg.setLineJoin("none"); lg.line(f)
  for i = 1, #pts do lg.circle("fill", pts[i][1], pts[i][2], w/2) end
end
local function bez(x0,y0,x1,y1,x2,y2,x3,y3,n)
  local r = {}
  for i = 0, n or 14 do
    local t = i/(n or 14); local s = 1-t
    r[#r+1] = { s*s*s*x0+3*s*s*t*x1+3*s*t*t*x2+t*t*t*x3, s*s*s*y0+3*s*s*t*y1+3*s*t*t*y2+t*t*t*y3 }
  end
  return r
end
local function arcline(x, y, rx, ry, a0, a1, w, col)
  local r = {}
  for i = 0, 14 do local a = a0+(a1-a0)*i/14; r[#r+1] = { x+cos(a)*rx, y+sin(a)*ry } end
  path(r, w, col)
end
local quad
local function vgrad(y0, y1, c0, c1)
  c0, c1 = hex(c0), hex(c1)
  quad:setVertices({ {0,y0,0,0,c0[1],c0[2],c0[3],1}, {W,y0,0,0,c0[1],c0[2],c0[3],1},
                     {W,y1,0,0,c1[1],c1[2],c1[3],1}, {0,y1,0,0,c1[1],c1[2],c1[3],1} })
  lg.setColor(1,1,1,1); lg.draw(quad)
end
local halo
local function glow(x, y, r, a, col)
  C(col or "#ffe482", a); lg.draw(halo, x, y, 0, r, r)
end

local fonts = {}
local function text(s, x, y, size, fill, align)
  size = floor(size + .5)
  local f = fonts[size]
  if not f then f = lg.newFont("fonte.ttf", size); fonts[size] = f end
  lg.setFont(f)
  local w = f:getWidth(s)
  local tx = align == "left" and x or align == "right" and x - w or x - w/2
  local ty, o = y - f:getHeight()/2, max(2, size*.11)
  C(INK)
  for i = 0, 11 do lg.print(s, tx + cos(i/12*TAU)*o, ty + sin(i/12*TAU)*o) end
  C(fill or "#ffffff"); lg.print(s, tx, ty)
end

---------------- som ----------------
local RATE = 22050
local muted, sfxCache, timers, music, calmMusic = false, {}, {}, nil, nil
local function wave(type, ph)
  if type == "square" then return (ph % 1 < .5) and 1 or -1
  elseif type == "triangle" then return 4*abs((ph % 1) - .5) - 1
  elseif type == "sawtooth" then return 2*(ph % 1) - 1 end
  return sin(ph*TAU)
end
local function addNote(sd, at, f0, f1, d, type, v, floorv)
  local n, total, ph = floor(d*RATE), sd:getSampleCount(), 0
  local i0 = floor(at*RATE)
  for i = 0, n-1 do
    local k = i/n
    ph = ph + f0*((f1/f0)^k)/RATE
    local amp = v*((floorv or .001)/v)^k * min(1, i/40)
    local j = (i0+i) % total
    sd:setSample(j, max(-1, min(1, sd:getSample(j) + wave(type, ph)*amp)))
  end
end
local function beep(f0, f1, d, type, v)
  if muted then return end
  local key = table.concat({f0, f1, d, type or "square", v or .07}, "_")
  local s = sfxCache[key]
  if not s then
    local sd = love.sound.newSoundData(floor(d*RATE)+1, RATE, 16, 1)
    addNote(sd, 0, f0, f1, d, type or "square", (v or .07)*2)
    s = love.audio.newSource(sd); sfxCache[key] = s
  end
  s:stop(); s:play()
end
local function after(sec, fn) timers[#timers+1] = { t = sec, fn = fn } end

local MELODY = {
  72,76,79,76,81,79,76,0, 77,81,84,81,79,0,76,74, 72,76,79,84,83,81,79,0, 74,77,79,83,86,0,83,79,
  84,0,84,83,81,79,76,79, 81,0,81,79,77,76,74,77, 76,79,76,72,74,77,79,83, 84,79,76,79,84,0,0,0 }
local BASS = { 48,53,48,55,48,53,55,48 }
local function hz(n) return 440*2^((n-69)/12) end
local function buildMusic(calm)
  local len = 60/(calm and 92 or 150)/2
  local sd = love.sound.newSoundData(floor(64*len*RATE), RATE, 16, 1)
  local function note(n, at, d, type, v) addNote(sd, at, hz(n), hz(n), d, type, v, .0005) end -- já com volume 50%
  for i = 0, 63 do
    local beat, root, at, m = i % 8, BASS[floor(i/8)+1], i*len, MELODY[i+1]
    if m > 0 then note(calm and m-12 or m, at, len*(calm and 2.2 or .9), calm and "sine" or "square", calm and .09 or .035) end
    note(beat%2 == 1 and root+7 or root, at, len*(beat%2 == 1 and .5 or .9), "triangle", beat%2 == 1 and .06 or .12)
    if not calm then
      if beat%2 == 1 then note(root+16, at, .07, "square", .015) end
      if beat%4 == 0 then note(36, at, .09, "sine", .18) end
      note(120, at, .02, "square", beat%2 == 1 and .008 or .004)
    end
  end
  local s = love.audio.newSource(sd); s:setLooping(true); s:setVolume(1)
  return s
end

---------------- estado ----------------
local DAY = {
  { nome="Manhã",      sky={"#58c2ff","#d8f6ff"}, tint="#ffffff", sun=.36, sunCol="#ffe14d" },
  { nome="Tarde",      sky={"#4f9fe6","#ffe9b0"}, tint="#ffeccb", sun=.52, sunCol="#ffd23f" },
  { nome="Pôr do sol", sky={"#7a6fd0","#ffb36b"}, tint="#ffc7a0", sun=.72, sunCol="#ff9a3c" },
  { nome="Anoitecer",  sky={"#43398a","#ff8a80"}, tint="#b39acb", sun=.92, sunCol="#ff6b4a" },
  { nome="Noite",      sky={"#1b2466","#6d7fd0"}, tint="#7783bd" } }
local COLORS = { "#ff5d5d","#ffb62e","#3fc46b","#8b6cf0","#ff7fb6","#2f8fe8" }

state = "menu"; level, baseScore, falls, finT, hugT, overT = 1, 0, 0, 0, 0, 0
t, score, bones, best = 0, 0, 0, 0
dog, chunks, parts = {}, {}, {}
cat = { l=1, x=0, gap=8, timer=1, z=10 }
local safe, camX, camZ, reason = 1, 0, 0, ""

local function day() return DAY[min(level, #DAY)] end
local function rnd(n) return love.math.random(n) end
local function R() return love.math.random() end
local function laneX(l) return (l-1)*LANE end

local function save() love.filesystem.write("salvo.txt", best .. " " .. (muted and 1 or 0)) end
local function load_()
  local s = love.filesystem.read("salvo.txt")
  if s then local b, m = s:match("(%d+) (%d)"); best = tonumber(b) or 0; muted = m == "1" end
end

---------------- mundo ----------------
local function makeChunk(i)
  local z, prev = i*CH, safe
  if i > 1 then
    local o = {}
    for l = safe-1, safe+1 do if l >= 0 and l <= 2 then o[#o+1] = l end end
    safe = o[rnd(#o)]
  end
  local c = { i=i, z=z, safe=safe, prev=prev, boats={}, obs={}, bones={} }
  for l = 0, 2 do
    local need, stop = (l == safe or l == prev), CH
    if i > 1 and R() < .6 then stop = CH-3.2 end
    if i > 1 and not need and R() < .45 then stop = 9 end
    if i > 1 and l == prev and prev ~= safe and R() < .5 then stop = 11 end
    c.boats[l] = { l=l, z0=z, z1=z+stop, col=COLORS[rnd(#COLORS)] }
    if i > 1 and stop > 9 then
      local kind
      if l == safe and prev == safe and R() < .65 then kind = R() < .55 and "crate" or "boom"
      elseif l == prev and prev ~= safe and stop > 11 then kind = "mast"
      elseif not need and R() < .6 then kind = ({"crate","boom","mast"})[rnd(3)] end
      if kind then c.obs[#c.obs+1] = { l=l, z=z+(kind == "mast" and 11 or 8.5), type=kind } end
    end
  end
  if i > 0 then
    local ob
    for _, o in ipairs(c.obs) do if o.l == safe then ob = o break end end
    for k = 0, 1 do
      local bz, y = z+6+k*3.5, .7
      if ob and ob.type == "crate" then y = .7 + max(0, 1.4-abs(bz-ob.z)*.45) end
      c.bones[#c.bones+1] = { l=safe, z=bz, y=y, got=false }
    end
  end
  return c
end
local function chunkAt(z)
  for _, c in ipairs(chunks) do if z >= c.z and z < c.z+CH then return c end end
end
local function solid(l, z)
  local c = chunkAt(z); if not c then return true end
  return z <= c.boats[l].z1 + .25
end

local function reset()
  safe = 1; chunks = {}
  for i = 0, 7 do chunks[#chunks+1] = makeChunk(i) end
  dog = { z=2, l=1, x=0, y=0, vy=0, slide=0, off=0, sink=0, speed=11, queued=0, grav=27 }
  score, bones, parts, overT, hugT = baseScore, 0, {}, 0, 0
  cat.l, cat.x, cat.gap, cat.timer, cat.z = 1, 0, 8, 1, 10
end

local function start()
  reset(); state = "play"
  beep(420,700,.12,"sawtooth"); after(.15, function() beep(420,650,.12,"sawtooth") end)
end
local function newGame() level, baseScore, falls = 1, 0, 0; start() end
local function retry() if falls >= MAXQUEDAS then newGame() else start() end end
local function nextLevel()
  if level >= FASES then state = "finale"; finT = 0; parts = {}; return end
  level, baseScore, falls = level+1, score, 0; start()
end

local function jump()
  local T = JUMPD/dog.speed
  dog.grav = 8*JUMPH/(T*T); dog.vy = 4*JUMPH/T; dog.y = .002; dog.slide = 0; dog.queued = 0
  beep(280,760,.18)
end
function act(a)
  if state == "menu" then if a == "up" or a == "ok" then start() end return end
  if state == "over" then if overT > .9 and (a == "up" or a == "ok") then retry() end return end
  if state == "hug" then if hugT > 1.5 and (a == "up" or a == "ok") then nextLevel() end return end
  if state == "finale" then if finT > 3 and (a == "up" or a == "ok") then newGame() end return end
  if state ~= "play" then return end
  if a == "left" and dog.l > 0 then dog.l = dog.l-1; beep(300,380,.07,"triangle") end
  if a == "right" and dog.l < 2 then dog.l = dog.l+1; beep(300,380,.07,"triangle") end
  if a == "up" then if dog.y <= .001 and dog.off < .12 then jump() else dog.queued = .16 end end
  if a == "down" then
    dog.slide = .7; if dog.y > 0 then dog.vy = -18 end
    beep(260,120,.15,"triangle")
  end
end

---------------- gato ----------------
local function catFactor() return 1.1^(level-1) * .98^bones end
local function laneFree(l, z)
  for d = 0, 5 do if not solid(l, z+d) then return false end end
  local c = chunkAt(z+3)
  if c then for _, o in ipairs(c.obs) do if o.l == l and o.type == "mast" and o.z > z-1 and o.z < z+6 then return false end end end
  return true
end
local function moveCat(dt)
  cat.gap = max(GAPMIN, min(GAPMAX, cat.gap + dog.speed*(1.68*catFactor()-1)*dt))
  cat.z = dog.z + cat.gap; cat.timer = cat.timer - dt
  local near, blocked = cat.gap < 3, not laneFree(cat.l, cat.z)
  if cat.timer <= 0 or (blocked and cat.timer < .5) then
    local o, free = {}, {}
    for _, l in ipairs({cat.l-1, cat.l+1}) do
      if l >= 0 and l <= 2 then o[#o+1] = l; if laneFree(l, cat.z) then free[#free+1] = l end end
    end
    local pick = #free > 0 and free or o
    if #free > 0 or not blocked then cat.l = pick[rnd(#pick)]; beep(1100,700,.09,"sine",.04) end
    cat.timer = near and 1.4+R() or .7+R()*1.1
  end
end

---------------- lógica ----------------
local function P(x, y, z)
  local s = F/max(.6, z-camZ)
  return { x = W/2+(x-camX)*s, y = HOR+(CAMY-y)*s, s = s }
end
local function fall(why) falls = falls+1; state = "sink"; reason = why; dog.sink = 0 end
local function splash()
  local p = P(dog.x, -.5, dog.z)
  for i = 1, 36 do parts[#parts+1] = { x=p.x, y=p.y, vx=(R()-.5)*300, vy=-150-R()*350, r=3+R()*8, life=1 } end
  beep(500,60,.5,"sawtooth",.1)
end
local function saveBest() if score > best then best = score; save() end end
local function hug()
  state, hugT, parts = "hug", 0, {}; score = score+200; saveBest()
  for i, f in ipairs({523,659,784,1047}) do after((i-1)*.13, function() beep(f,f*1.01,.35,"triangle",.14) end) end
end

function update(dt)
  t = t+dt
  for i = #parts, 1, -1 do
    local p = parts[i]
    p.x, p.y, p.vy, p.life = p.x+p.vx*dt, p.y+p.vy*dt, p.vy+800*dt, p.life-dt
    if p.life <= 0 then table.remove(parts, i) end
  end
  if state == "hug" then hugT = hugT+dt; if hugT > 5 then nextLevel() end return end
  if state == "sink" or state == "over" then cat.gap = cat.gap+6*dt; cat.z = dog.z+cat.gap end
  if state == "finale" then finT = finT+dt; return end
  if state == "over" then
    overT = overT+dt
    if overT > (falls >= MAXQUEDAS and 6 or 3.5) then retry() end
    return
  end
  if state == "sink" then
    local was = dog.sink
    dog.sink = dog.sink+dt; dog.y = dog.y - dt*(3+dog.sink*6)
    if was == 0 or (was < .2 and dog.sink >= .2) then splash() end
    if dog.sink > 1 then state = "over"; overT = 0; saveBest() end
    return
  end
  if state ~= "play" then return end
  dog.speed = min(20, 11+dog.z/110)
  dog.z = dog.z + dog.speed*dt
  dog.x = dog.x + (laneX(dog.l)-dog.x)*min(1, dt*16)
  moveCat(dt); cat.x = cat.x + (laneX(cat.l)-cat.x)*min(1, dt*10)
  dog.slide, dog.queued = max(0, dog.slide-dt), max(0, dog.queued-dt)
  local lane = max(0, min(2, floor(dog.x/LANE+.5)+1))
  local ground = solid(lane, dog.z)
  if dog.y > 0 or dog.vy > 0 then
    dog.vy = dog.vy - dog.grav*dt; dog.y = dog.y + dog.vy*dt
    if dog.y <= 0 then
      dog.y, dog.vy = 0, 0
      if not ground then return fall("Pulou errado: tchibum!") end
      if dog.queued > 0 then jump() end
    end
    dog.off = dog.y == 0 and 0 or 1
  elseif not ground then
    dog.off = dog.off+dt; if dog.off > .09 then return fall("Caiu na água!") end
  else dog.off = 0 end
  for _, c in ipairs(chunks) do for _, o in ipairs(c.obs) do
    if abs(o.z-dog.z) < .45 and abs(laneX(o.l)-dog.x) < 1.1 then
      if o.type == "mast" or (o.type == "crate" and dog.y < .65) or (o.type == "boom" and not (dog.slide > 0 and dog.y < .3)) then
        beep(160,70,.25,"square",.12)
        return fall(({mast="Bateu no mastro!", crate="Tropeçou na caixa!", boom="Bateu na vela!"})[o.type])
      end
    end
  end end
  for _, c in ipairs(chunks) do for _, b in ipairs(c.bones) do
    if not b.got and abs(b.z-dog.z) < .7 and abs(laneX(b.l)-dog.x) < 1 and abs(b.y-(dog.y+.7)) < 1 then
      b.got = true; bones = bones+1; beep(900,1500,.08,"square",.05)
    end
  end end
  score = baseScore + floor(dog.z-2) + bones*10
  if cat.gap <= GAPMIN+.05 and abs(dog.x-cat.x) < .9 then return hug() end
  if chunks[1].z+CH < dog.z-8 then
    table.remove(chunks, 1); chunks[#chunks+1] = makeChunk(chunks[#chunks].i+1)
  end
end

---------------- desenho ----------------
local function background()
  local D = day()
  vgrad(0, HOR+2, D.sky[1], D.sky[2])
  if D.sun then oval(W*.82, HOR*D.sun, H*.05, H*.05, D.sunCol) end
  for i = 0, 3 do
    local x, y = ((i*W*.29+t*8) % (W+160))-80, HOR*(.25+(i%3)*.17)
    C("#ffffff"); lg.circle("fill",x,y,16); lg.circle("fill",x+20,y-9,21); lg.circle("fill",x+44,y,15); lg.rectangle("fill",x,y,44,15)
  end
  local hw = min(W, 560)
  for i = 0, 8 do oval(hw*i*.27, HOR+12, hw*.2, 30+(i%2)*22, i%2 == 1 and "#62c370" or "#7ed37f", 0, 2) end
  for i = 0, floor(W/65) do
    local x, h = 16+i*65, 14+(i*7)%13
    C(COLORS[i%6+1]); lg.rectangle("fill", x, HOR-h, 17, h)
    shape({V(x-3,HOR-h),V(x+8.5,HOR-h-10),V(x+20,HOR-h)}, "#c8553d", 1.5)
  end
  local lx = W*.15
  shape({V(lx-16,HOR),V(lx-11,HOR-62),V(lx+11,HOR-62),V(lx+16,HOR)}, "#ffffff", 2)
  C("#ff5d5d"); lg.rectangle("fill", lx-13, HOR-44, 26, 12); oval(lx, HOR-68, 8, 8, "#ffe14d")
  local nm = floor(W/45)
  for i = 0, nm do
    local x, h = W*(i/nm)+((i*37)%23)-10, 34+(i*29)%40
    line(V(x,HOR), V(x,HOR-h), 2, "#6b5a80")
    if i%2 == 1 then shape({V(x+2,HOR-h),V(x+17,HOR-9),V(x+2,HOR-9)}, "#ffffff", 1.2) end
  end
  vgrad(HOR, HOR+(H-HOR)*.4, "#7fdcea", "#2aa9d6"); vgrad(HOR+(H-HOR)*.4, H, "#2aa9d6", "#0d6fae")
  local off = floor(camZ/2.5)
  lg.setLineWidth(2)
  for k = 26, 1, -1 do
    local wz = (off+k)*2.5
    for j = -6, 6 do
      local h = abs(sin((off+k)*12.9+j*78.2)*43758) % 1
      local p = P(j*3.6+h*3+sin(t*1.5+h*9)*.3, -.8, wz)
      if p.y <= H and p.y >= HOR+3 and p.x > -40 and p.x < W+40 then
        C("#ffffff", .55); lg.setLineWidth(2)
        lg.arc("line", "open", p.x, p.y-p.s*.15, p.s*.35, .7, 2.4, 8)
      end
    end
  end
end

local function sideBoats()
  local off = floor(camZ/11)
  for k = 9, 0, -1 do for _, side in ipairs({-1,1}) do
    local i = off+k
    local z, x = i*11+(side > 0 and 5 or 0), side*(6.4+(i%3)*.6)
    local col = COLORS[(i*5+(side > 0 and 2 or 0)) % 6 + 1]
    if z-camZ >= 3.5 then
      local bob = sin(t*2+i+side)*.08
      local function q(dx,y,dz) return P(x+dx, y+bob, z+dz) end
      shape({q(-1.1,.1,0),q(1.1,.1,0),q(.8,-.8,0),q(-.8,-.8,0)}, col)
      shape({q(-1.1,.1,0),q(1.1,.1,0),q(.7,.1,4),q(0,.1,5.5),q(-.7,.1,4)}, "#fff3d6")
      line(q(0,.1,2), q(0,5,2), max(2, q(0,0,2).s*.12), "#8a5a35")
      shape({q(0,5,2),q(side*1.5,1.2,2),q(0,1.2,2)}, i%2 == 1 and "#ffffff" or "#ffe9a8")
      shape({q(0,5,2),q(0,4.5,2),q(-side*.8,4.75,2)}, col, 1.5)
    end
  end end
end

local function boat(b)
  local x, w, z0, z1 = laneX(b.l), 1.02, max(b.z0+.15, camZ+1.2), b.z1
  if z1-z0 < .3 or z0-camZ > 70 then return end
  local zm = z1 - min(1.6, (z1-z0)*.4)
  local L = { P(x-w,0,z0), P(x-w,0,zm), P(x,0,z1+.25), P(x+w,0,zm), P(x+w,0,z0) }
  local d = -.75
  if x-camX > w then shape({L[1],L[2],P(x-w*.8,d,zm),P(x-w*.8,d,z0)}, b.col) end
  if x-camX < -w then shape({L[5],L[4],P(x+w*.8,d,zm),P(x+w*.8,d,z0)}, b.col) end
  shape({L[1],L[5],P(x+w*.8,d,z0),P(x-w*.8,d,z0)}, b.col)
  shape({P(x-w*.92,-.28,z0),P(x+w*.92,-.28,z0),P(x+w*.89,-.45,z0),P(x-w*.89,-.45,z0)}, "#ffffff", 0)
  shape(L, "#ffffff")
  shape({P(x-w+.17,0,z0+.2),P(x-w+.17,0,zm),P(x,0,z1-.25),P(x+w-.17,0,zm),P(x+w-.17,0,z0+.2)}, "#e9ad66", 1.5)
  for _, dx in ipairs({-.42,0,.42}) do
    local a, c = P(x+dx,0,z0+.2), P(x+dx,0,max(z0+.2,zm))
    lg.setColor(.47,.25,.12,.45); lg.setLineWidth(1.3); lg.line(a.x,a.y,c.x,c.y)
  end
  local s = P(x,-.55,z0)
  oval(s.x,s.y,s.s*.17,s.s*.17,"#ff5d5d",0,2); oval(s.x,s.y,s.s*.07,s.s*.07,"#ffffff",0,1.5)
end

local function obstacle(o)
  local x = laneX(o.l)
  local p = P(x,0,o.z); local s = p.s
  if o.type == "crate" then
    local function q(dx,y,dz) return P(x+dx,y,o.z+(dz or 0)) end
    shape({q(-.75,.8),q(.75,.8),q(.75,.8,.7),q(-.75,.8,.7)}, "#d9964a")
    shape({q(-.75,0),q(.75,0),q(.75,.8),q(-.75,.8)}, "#b9762f")
    line(q(-.68,.07),q(.68,.73),s*.08,"#8a5222"); line(q(-.68,.73),q(.68,.07),s*.08,"#8a5222")
  elseif o.type == "boom" then
    for _, dx in ipairs({-.95,.95}) do
      line(P(x+dx,0,o.z),P(x+dx,2.1,o.z),s*.17,INK); line(P(x+dx,0,o.z),P(x+dx,2.1,o.z),s*.1,"#a86b3c")
    end
    shape({P(x-1,2.15,o.z),P(x+1,2.15,o.z),P(x+1,1,o.z),P(x-1,1,o.z)}, "#fff8e7")
    for _, dx in ipairs({-.6,0,.6}) do
      shape({P(x+dx-.15,2.1,o.z),P(x+dx+.15,2.1,o.z),P(x+dx+.15,1.05,o.z),P(x+dx-.15,1.05,o.z)}, "#ff5d5d", 0)
    end
    local a = P(x,1.5,o.z); local u = a.s*.3 -- seta para baixo
    shape({V(a.x-u*.45,a.y-u),V(a.x+u*.45,a.y-u),V(a.x+u*.45,a.y),V(a.x+u,a.y),V(a.x,a.y+u),V(a.x-u,a.y),V(a.x-u*.45,a.y)}, "#ffe14d")
  else
    line(P(x,0,o.z),P(x,4.6,o.z),s*.42,INK); line(P(x,0,o.z),P(x,4.6,o.z),s*.3,"#a86b3c")
    for _, y in ipairs({.5,1,1.5}) do line(P(x-.18,y,o.z),P(x+.18,y+.15,o.z),s*.09,"#ffe14d") end
    shape({P(x,4.6,o.z),P(x+.9,4.3,o.z),P(x,3.9,o.z)}, "#ff5d5d")
    oval(p.x,p.y,s*.45,s*.12,"#f4d28c")
  end
end

local function boneIcon(r)
  for _, k in ipairs({{-2,-.8},{-2,.8},{2,-.8},{2,.8}}) do oval(k[1]*r,k[2]*r,r*1.05,r*1.05,"#ffffff",0,max(1.5,min(3,r*.5))) end
  C("#ffffff"); lg.rectangle("fill",-2*r,-r*.75,4*r,r*1.5)
end
local function bone(b)
  local p = P(laneX(b.l), b.y+sin(t*5+b.z)*.08, b.z)
  lg.push(); lg.translate(p.x,p.y); lg.rotate(-.5+sin(t*3+b.z)*.3); boneIcon(p.s*.11); lg.pop()
end

local function shadow(x, z, r)
  local c, l = chunkAt(z), floor(x/LANE+.5)+1
  if c and l >= 0 and l <= 2 and solid(l,z) then
    local p = P(x,0,z); oval(p.x,p.y,p.s*r,p.s*r*.25,"#281432",0,0,.28)
  end
end

local function drawDog()
  if state == "play" or state == "menu" then shadow(dog.x, dog.z, .6) end
  local p = P(dog.x,dog.y,dog.z)
  local u, run, sl = p.s, state == "menu" and 0 or t*18, dog.slide > 0
  lg.push(); lg.translate(p.x,p.y)
  if state == "sink" then lg.rotate(dog.sink*2) end
  if sl then lg.scale(1.2,.55) else lg.translate(0, -abs(sin(run))*u*.07) end
  local fur, dark = "#c98545", "#8c5227"
  local function o(x,y,rx,ry,c,r) oval(x*u,y*u,rx*u,ry*u,c,r) end
  for _, s in ipairs({-1,1}) do
    local lift = dog.y > 0 and .18 or max(0, sin(run+(s > 0 and pi or 0)))*.25
    o(s*.26,-.2-lift,.13,.24,dark); o(s*.27,-.04-lift,.16,.1,"#fff1d8")
  end
  o(0,-.62,.46,.48,fur); o(0,-.47,.27,.27,"#fff1d8")
  o(0,-1.3,.43,.39,fur)
  local fl = sin(run)*.18 + (dog.y > 0 and .5 or 0)
  o(-.45,-1.25-fl*.2,.17,.35,dark,.35+fl); o(.45,-1.25-fl*.2,.17,.35,dark,-.35-fl)
  o(0,-1.52,.13,.1,dark)
  arcline(0,-.99*u,.31*u,.09*u,0,pi,u*.11,"#e8334a")
  o(0,-.87,.08,.08,"#ffe14d")
  local wag = sin(t*14)*.3
  line(V(0,-.55*u),V(wag*u,-1.02*u),u*.19,INK); line(V(0,-.55*u),V(wag*u,-1.02*u),u*.13,fur); o(wag,-1.02,.09,.09,"#fff1d8")
  lg.pop()
end

local function drawCat()
  local z = cat.z; local c = chunkAt(z); if not c then return end
  local l = cat.l
  local b, y = c.boats[l], 0
  if b.z1 < c.z+CH and z > b.z1-1.5 then local a = b.z1-1.5; y = sin(min(1,(z-a)/(c.z+CH+1-a))*pi)*1.6 end
  local under = false
  for _, o in ipairs(c.obs) do
    if o.l == l and o.type == "crate" and abs(z-o.z) < 2 then y = max(y, cos((z-o.z)/2*pi/2)*1.4) end
    if o.l == l and o.type == "boom" and abs(z-o.z) < 1.4 then under = true end
  end
  shadow(cat.x,z,.45)
  local p = P(cat.x,y,z)
  local u, run = p.s*1.15, state == "menu" and 0 or t*22
  lg.push(); lg.translate(p.x,p.y); if under then lg.scale(1.15,.55) end
  local fur, st = "#ff9b2f", "#d9660f"
  local function o(x,y,rx,ry,c) oval(x*u,y*u,rx*u,ry*u,c) end
  for _, s in ipairs({-1,1}) do o(s*.23,-.14-max(0,sin(run+(s > 0 and pi or 0)))*.22,.11,.18,"#ffffff") end
  o(0,-.5,.36,.38,fur)
  for _, k in ipairs({-.66,-.5,-.34}) do line(V(-.2*u,k*u),V(.2*u,k*u),u*.06,st) end
  for _, s in ipairs({-1,1}) do shape({V(s*.39*u,-1.08*u),V(s*.37*u,-1.55*u),V(s*.08*u,-1.34*u)}, fur) end
  o(0,-1.08,.41,.34,fur)
  local look = state ~= "play" or sin(t*1.3) > .8
  if look then
    for _, s in ipairs({-1,1}) do o(s*.15,-1.12,.11,.13,"#ffffff"); o(s*.14,-1.1,.05,.08,INK) end
    o(0,-.96,.05,.035,"#ff6f8d")
    for _, s in ipairs({-1,1}) do for _, k in ipairs({-.98,-.9}) do line(V(s*.2*u,-.95*u),V(s*.55*u,k*u),1.5,INK) end end
    if state ~= "play" and state ~= "menu" then o(0,-.86,.07,.09,"#ff6f8d") end
  else
    for _, k in ipairs({-.13,0,.13}) do line(V(k*u,-1.38*u),V(k*u,-1.22*u),u*.05,st) end
  end
  local w = sin(t*6)*.25
  local tail = bez(0,-.35*u, .7*u,-.3*u, (.5+w)*u,-.9*u, (.55+w)*u,-1.25*u)
  path(tail,u*.17,INK); path(tail,u*.11,fur)
  lg.pop()
end

local function heart(x, y, r, fill, a)
  local pts = {}
  for _, s in ipairs({ bez(x,y+r*.9, x-r*1.7,y-r*.2, x-r*.8,y-r*1.4, x,y-r*.45, 12),
                       bez(x,y-r*.45, x+r*.8,y-r*1.4, x+r*1.7,y-r*.2, x,y+r*.9, 12) }) do
    for i = 1, #s-1 do pts[#pts+1] = V(s[i][1], s[i][2]) end
  end
  shape(pts, fill or "#ff4d6d", max(2, r*.1), a)
end

local function drawHug()
  local k, u, cy, sway = min(1,hugT/.6), min(W*.3, H*.15), H*.74, sin(t*3)*.04
  lg.push(); lg.translate(W/2,cy); lg.rotate(sway)
  local function o(x,y,rx,ry,c,r) oval(x*u,y*u,rx*u,ry*u,c,r,3) end
  local function arm(a,b,c,col)
    local pts = bez(a[1]*u,a[2]*u, (a[1]+2*b[1])/3*u,(a[2]+2*b[2])/3*u, (c[1]+2*b[1])/3*u,(c[2]+2*b[2])/3*u, c[1]*u,c[2]*u)
    path(pts,.22*u,INK); path(pts,.16*u,col)
  end
  local function happy(x,y) arcline(x*u,y*u,.09*u,.09*u,pi*1.1,pi*1.9,u*.035,INK) end
  local slide = (1-k)*1.2
  oval(0,.04*u,1.3*u,.16*u,"#281432",0,0,.28)
  lg.push(); lg.translate(-(.45+slide)*u,0); lg.rotate(.08)
  local fur, dark = "#c98545", "#8c5227"
  o(-.45,-.35,.16,.1,fur,-.6); o(-.18,-.08,.19,.11,"#fff1d8"); o(.18,-.08,.19,.11,"#fff1d8")
  o(0,-.55,.45,.5,fur); o(.05,-.45,.27,.31,"#fff1d8")
  o(0,-1.3,.5,.45,fur); o(-.47,-1.25,.17,.4,dark,.35); o(.4,-1.45,.15,.32,dark,-.5)
  o(.1,-1.13,.27,.2,"#fff1d8"); o(.13,-1.24,.1,.07,INK); o(.14,-.98,.07,.1,"#ff6f8d")
  happy(-.14,-1.36); happy(.3,-1.36)
  arcline(0,-.91*u,.33*u,.09*u,0,pi,u*.11,"#e8334a")
  lg.pop()
  lg.push(); lg.translate((.45+slide)*u,0); lg.rotate(-.1)
  local cf = "#ff9b2f"
  arm({.2,-.35},{.8,-.3},{.62,-1},cf)
  o(-.16,-.08,.14,.1,"#ffffff"); o(.16,-.08,.14,.1,"#ffffff")
  o(0,-.5,.34,.42,cf); o(-.04,-.45,.2,.27,"#fff1d8")
  for _, sd in ipairs({-1,1}) do shape({V(sd*.43*u,-1.2*u),V(sd*.4*u,-1.7*u),V(sd*.09*u,-1.48*u)}, cf, 3) end
  o(0,-1.17,.45,.38,cf); o(-.05,-1.04,.2,.13,"#fff1d8"); o(-.06,-1.11,.055,.04,"#ff6f8d")
  happy(-.22,-1.22); happy(.13,-1.22)
  for _, sd in ipairs({-1,1}) do for _, dy in ipairs({-.02,.08}) do
    line(V(sd*.22*u,(-1.05+dy*.3)*u), V(sd*.6*u,(-1.08+dy)*u), 2, INK) end end
  lg.pop()
  if k >= 1 then
    arm({-.3,-.7},{.2,-.35},{.62,-.66},fur); arm({.3,-.72},{-.05,-.5},{-.55,-.8},cf)
    o(.62,-.66,.11,.1,"#fff1d8"); o(-.55,-.8,.09,.09,"#ffffff")
  end
  lg.pop()
  if hugT > .6 then
    local pop = min(1,(hugT-.6)/.3)
    heart(W/2, cy-u*2.35, u*.42*pop*(1+sin(t*7)*.07))
    for i = 0, 7 do
      local a = (hugT*.35+i/8) % 1
      heart(W/2+sin(i*2.4+t)*W*.33*(.4+a), cy-u*.6-a*H*.34, u*(.07+(i%3)*.03), i%2 == 1 and "#ff8fab" or "#ff4d6d", 1-a)
    end
  end
end

local function lighting()
  local n = min(level,5); if n == 1 then return end
  lg.setBlendMode("multiply","premultiplied"); C(day().tint); lg.rectangle("fill",0,0,W,H); lg.setBlendMode("alpha")
  if n < 4 then return end
  local night = n == 5
  for i = 0, (night and 60 or 16)-1 do
    local x, y = (i*97.3)%W, (i*53.7)%(HOR*.55)
    C("#ffffff", .5+.5*sin(t*2+i)); lg.circle("fill",x,y,1+(i%3)*.6)
  end
  if night then
    local x, y, r = W*.82, HOR*.46, H*.045
    glow(x,y,r*2.6,.35); oval(x,y,r,r,"#fff6c9")
    oval(x-r*.3,y-r*.2,r*.2,r*.2,"#e8dca0",0,0); oval(x+r*.25,y+r*.35,r*.14,r*.14,"#e8dca0",0,0)
  end
  for i = 0, floor(W/65) do local x, y = 24+i*65, HOR-7; C("#ffe680"); lg.rectangle("fill",x-3,y-3,6,6); glow(x,y,13,.5) end
  local lx, ly, a = W*.15, HOR-68, sin(t*.9)*1.2
  lg.setColor(1,.94,.63,.22); lg.polygon("fill", lx,ly, lx+sin(a)*360,ly-28, lx+sin(a)*360,ly+28)
  glow(lx,ly,30,.9)
  for _, c in ipairs(chunks) do for l = 0, 2 do
    local b = c.boats[l]; local d = b.z1-camZ
    if d >= 3 and d <= 60 then
      local p = P(laneX(b.l),.12,b.z1); glow(p.x,p.y,max(5,p.s*.45),.75); oval(p.x,p.y,p.s*.07,p.s*.07,"#fff3a0",0,0)
    end
  end end
end

local function finale()
  local fs = 28
  vgrad(0, H*.55, "#0b1038", "#35427f"); vgrad(H*.55, H, "#35427f", "#141a45")
  for i = 0, 89 do C("#ffffff", .55+.45*sin(t*2+i)); lg.circle("fill",(i*97.3)%W,(i*53.7)%(H*.46),1+(i%3)*.6) end
  local mr = min(W,H)*.075
  oval(W*.8,H*.27,mr,mr,"#fff6c9"); oval(W*.8-mr*.3,H*.27-mr*.2,mr*.22,mr*.22,"#e8dca0",0,0)
  local sea, deck = H*.52, H*.64
  C("#1d4a7d"); lg.rectangle("fill",0,sea,W,H-sea)
  local nb = floor(W/80)
  for i = 0, nb do
    local x, y, m = W*(i/nb), sea+8+(i%2)*14+sin(t*1.5+i)*2, (i*23)%35
    line(V(x,y),V(x,y-60-m),3,"#0d1230")
    shape({V(x+3,y-55-m),V(x+26,y-12),V(x+3,y-12)}, "#aab3e0", 2)
    shape({V(x-28,y-6),V(x+28,y-6),V(x+18,y+9),V(x-18,y+9)}, "#2d2a5c", 2)
    oval(x,y,3,3,"#ffe680",0,0)
  end
  for i = 0, 5 do local y, w = sea+28+i*9, 26-i*3+sin(t*3+i)*6; line(V(W*.8-w,y),V(W*.8+w,y),3,"#fff6c9",.4) end
  C("#7a5236"); lg.rectangle("fill",0,deck,W,H-deck)
  for y = deck, H, 30 do line(V(0,y),V(W,y),2,INK,.6) end

  local u, cy, flick = min(W*.22, H*.15), H*.82, sin(t*13)*.5+sin(t*7.3)*.5
  glow(W/2, cy-u*.4, u*3.4, .55+flick*.06, "#ffaa3c")
  lg.push(); lg.translate(W/2,cy)
  local function o(x,y,rx,ry,c,a) oval(x*u,y*u,rx*u,ry*u,c,a,3) end
  local function thick(a,b,w,c) line(V(a[1]*u,a[2]*u),V(b[1]*u,b[2]*u),w*u+5,INK); line(V(a[1]*u,a[2]*u),V(b[1]*u,b[2]*u),w*u,c) end
  local function eye(x,y,shut)
    if shut then arcline(x*u,y*u,.08*u,.08*u,pi*1.1,pi*1.9,u*.035,INK)
    else o(x,y,.055,.075,INK); oval((x+.018)*u,(y-.025)*u,.018*u,.018*u,"#ffffff",0,0) end
  end
  oval(0,.1*u,1.9*u,.26*u,"#140a1e",0,0,.35)

  local function friend(s, phase)
    local dogF = s < 0
    local fur, light = dogF and "#c98545" or "#ff9b2f", "#fff1d8"
    local c = (t+phase) % 8
    local eating, x, bob = c > 5.6, s*1.12, sin(t*2+phase)*.02
    if not dogF then
      local tail = bez(1.3*u,-.15*u, 2.05*u,0, 1.9*u,-.7*u, (1.65+sin(t*2.5)*.12)*u,-.95*u)
      path(tail,u*.17+5,INK); path(tail,u*.17,fur)
    else thick({-1.35,-.15},{-1.75,-.35+sin(t*5)*.12},.14,fur) end
    o(x,-.45,.42,.5,fur); o(x-s*.1,-.38,.24,.32,light)
    o(x+s*.12,-.08,.3,.17,fur); o(x-s*.32,.02,.2,.11,light); o(x-s*.02,.07,.2,.11,light)
    local hx, hy = x-s*.08, -1.17+bob
    if dogF then
      o(hx-.4,hy+.05,.15,.36,"#8c5227",.35); o(hx,hy,.45,.41,fur); o(hx+.37,hy-.1,.14,.32,"#8c5227",-.45)
      o(hx+.12,hy+.14,.25,.18,light); o(hx+.18,hy+.05,.09,.065,INK)
    else
      for _, k in ipairs({-1,1}) do shape({V((hx+k*.4)*u,(hy-.02)*u),V((hx+k*.37)*u,(hy-.52)*u),V((hx+k*.08)*u,(hy-.3)*u)}, fur, 3) end
      o(hx,hy,.42,.36,fur); o(hx-.08,hy+.12,.19,.12,light); o(hx-.1,hy+.07,.05,.035,"#ff6f8d")
      for _, k in ipairs({-1,1}) do line(V((hx+k*.2)*u,(hy+.12)*u),V((hx+k*.56)*u,(hy+.08)*u),2,INK) end
    end
    eye(hx-s*.28,hy-.09,eating); eye(hx+s*.04,hy-.09,eating)
    if eating then o(hx-s*.14,hy+.27+sin(t*14)*.02,.06,.05,"#ff6f8d") end
    arcline(hx*u,(hy+.36)*u,.27*u,.07*u,0,pi,u*.09, dogF and "#e8334a" or "#3fc46b")
    local k = max(0,min(1,(c-5)/.6)) * (c < 7.2 and 1 or max(0,1-(c-7.2)/.8))
    local hand, fire, mouth = {x-s*.42, -.55-k*.05}, {s*.14, -.98+sin(t*3+phase)*.03}, {hx-s*.2, hy+.24}
    local tip = {fire[1]+(mouth[1]-fire[1])*k, fire[2]+(mouth[2]-fire[2])*k}
    return function()
      line(V((hand[1]+s*.2)*u,(hand[2]+.08)*u), V(tip[1]*u,tip[2]*u), u*.055, "#d9a066")
      if c < 6.7 then
        local b, size = min(1,c/5), c > 6 and .6 or 1
        local function mix(a,z) return (a+(z-a)*b)/255 end
        lg.push(); lg.translate(tip[1]*u,tip[2]*u); lg.rotate(s*.35)
        lg.setColor(mix(255,214),mix(255,140),mix(255,66))
        lg.rectangle("fill",-.12*u*size,-.1*u*size,.24*u*size,.2*u*size,.07*u*size)
        C(INK); lg.setLineWidth(2.5); lg.rectangle("line",-.12*u*size,-.1*u*size,.24*u*size,.2*u*size,.07*u*size)
        lg.pop()
      end
      thick({x-s*.2,-.62},hand,.14,fur); o(hand[1],hand[2],.11,.1,light)
    end
  end
  local armDog, armCat = friend(-1,0), friend(1,4)
  for i = 0, 8 do local a = i/9*TAU; o(cos(a)*.52,.06+sin(a)*.13,.11,.08, i%2 == 1 and "#8f95a8" or "#b4bacb") end
  thick({-.38,.1},{.34,-.08},.13,"#8a5a35"); thick({.38,.1},{-.34,-.08},.13,"#a86b3c")
  local function flame(w,h,c,ph)
    local sw = sin(t*9+ph)*.09
    local hh = h*(1+sin(t*11+ph*2)*.1)
    local pts = {}
    for _, seg in ipairs({ bez(-w*u,-.02*u, -w*1.2*u,-hh*.55*u, (sw-.05)*u,-hh*.55*u, sw*u,-hh*u),
                           bez(sw*u,-hh*u, (sw+.08)*u,-hh*.55*u, w*1.2*u,-hh*.55*u, w*u,-.02*u),
                           bez(w*u,-.02*u, w*.4*u,.09*u, -w*.4*u,.09*u, -w*u,-.02*u) }) do
      for i = 1, #seg-1 do pts[#pts+1] = V(seg[i][1],seg[i][2]) end
    end
    shape(pts,c,0)
  end
  flame(.33,.86,"#ff5a2a",0); flame(.23,.64,"#ffae26",2); flame(.12,.4,"#ffe96b",4)
  for i = 0, 13 do
    local a = (t*.45+i*.137) % 1
    oval(sin(i*4.1+t*2)*.3*u*(.3+a), (-.6-a*1.7)*u, u*.022, u*.022, "#ffd35a", 0, 0, 1-a)
  end
  armDog(); armCat()
  lg.pop()

  heart(W/2, cy-u*2.3, u*.22*(1+sin(t*3)*.08))
  text("VOCÊ VENCEU!", W/2, H*.11, fs*2, "#ffb62e")
  text("Noite de marshmallow", W/2, H*.11+fs*2.2, fs*1.1)
  text("Pontos: "..score, W/2, H*.11+fs*4, fs, "#ffe14d")
  if finT > 3 then text("Aperte A para jogar de novo", W/2, H*.95, fs*.95, "#ffe14d") end
end

local function panel(y, h)
  local w = 520; local x = (W-w)/2
  lg.setColor(1,.97,.91,.95); lg.rectangle("fill",x,y,w,h,22,22)
  C(INK); lg.setLineWidth(4); lg.rectangle("line",x,y,w,h,22,22)
end

local function draw()
  if state == "finale" then finale() return end
  camZ, camX = dog.z-CAMD, dog.x*.55
  background(); sideBoats()
  local boats = {}
  for _, c in ipairs(chunks) do for l = 0, 2 do boats[#boats+1] = c.boats[l] end end
  table.sort(boats, function(a,b) return a.z0 > b.z0 end)
  for _, b in ipairs(boats) do boat(b) end
  local items = {}
  local function add(z, f, a) items[#items+1] = { z=z, f=f, a=a } end
  for _, c in ipairs(chunks) do
    for _, o in ipairs(c.obs) do add(o.z, obstacle, o) end
    for _, b in ipairs(c.bones) do if not b.got then add(b.z, bone, b) end end
  end
  if state ~= "hug" then add(dog.z, drawDog); add(cat.z, drawCat) end
  table.sort(items, function(a,b) return a.z > b.z end)
  for _, it in ipairs(items) do if it.z-camZ > 2 and it.z-camZ < 70 then it.f(it.a) end end
  for _, p in ipairs(parts) do oval(p.x,p.y,p.r,p.r,"#e6fbff",0,1.5) end
  lighting()

  local fs = 28
  if state ~= "menu" then
    text("Pontos: "..score, 20, 32, fs*1.2, "#ffffff", "left")
    lg.push(); lg.translate(W-100, 32); lg.rotate(-.5); boneIcon(7); lg.pop()
    text(tostring(bones), W-20, 32, fs*1.2, "#ffffff", "right")
    text("Recorde: "..best, 20, 64, fs*.75, "#ffe14d", "left")
    text("Gato: "..floor(catFactor()*100+.5).."%", W-20, 64, fs*.75, "#ffb62e", "right")
    text("Fase "..level.."/"..FASES, W/2, 30, fs*.9)
    for i = 0, MAXQUEDAS-1 do heart(32+i*26, 96, 11, i < MAXQUEDAS-falls and "#ff4d6d" or "#9aa3b5") end
    if state == "play" and dog.z < 34 then
      text("FASE "..level.." - "..day().nome, W/2, H*.14, fs*1.5, "#ffb62e")
      text("Direcional move  |  A pula", W/2, H*.22, fs*.85)
    end
  end
  if state == "hug" then
    drawHug()
    text("PEGOU!", W/2, H*.14, fs*2.4, "#ffb62e")
    text("Fase "..level.." completa!", W/2, H*.14+fs*2.4, fs*1.1)
    text("Bônus +200  |  Pontos: "..score, W/2, H*.14+fs*4.1, fs*.9, "#ffe14d")
    if hugT > 1.5 then text(level < FASES and "Aperte A para a fase "..(level+1) or "Aperte A para o gran finale", W/2, H*.94, fs, "#ffe14d") end
  end
  if state == "menu" then
    text("PEGA O GATO!", W/2, H*.11, fs*2.1, "#ffb62e")
    text("Corrida na Marina", W/2, H*.11+fs*2.1, fs*1.2)
    panel(H*.26, fs*10.6)
    for i, s in ipairs({"Esquerda / direita: troca de barco","A ou cima: pula","Baixo: passa por baixo da vela",
                        "Osso deixa o gato mais lento","5 vidas por fase - 5 fases","SELECT: som  |  SELECT+START: sair"}) do
      text(s, W/2, H*.26+fs*(1.3+(i-1)*1.6), fs*.8)
    end
    text("Aperte A para correr", W/2, H*.92, fs*1.25*(1+sin(t*5)*.04), "#ffe14d")
  end
  if state == "over" then
    local over, left = falls >= MAXQUEDAS, MAXQUEDAS-falls
    local y = H*.24
    panel(y, fs*10.5)
    text(over and "FIM DE JOGO" or "TCHIBUM!", W/2, y+fs*1.8, fs*1.8, "#4fd0ff")
    text(reason, W/2, y+fs*3.9, fs)
    text("Pontos: "..score, W/2, y+fs*5.8, fs*1.2, "#ffe14d")
    if over then
      text("5 quedas na fase "..level, W/2, y+fs*7.6, fs*.9)
      text("Aperte A para voltar à fase 1", W/2, y+fs*9.2, fs*.9, "#ffb62e")
    else
      text(left == 1 and "Última chance!" or "Restam "..left.." vidas", W/2, y+fs*7.6, fs*.95, "#ff8fab")
      text("Fase "..level.." de novo em "..max(1, ceil(3.5-overT)).."...", W/2, y+fs*9.2, fs*.85)
    end
  end
end

---------------- LÖVE ----------------
local function resize()
  local w, h = lg.getDimensions()
  SC = h/600
  if w/SC < 620 then SC = w/620 end
  W, H = w/SC, h/SC
  F, HOR = H*.5, H*.31
  CAMY = (H*.83-HOR)*CAMD/F
end

function love.load()
  love.mouse.setVisible(false)
  lg.setLineStyle("smooth")
  load_()
  quad = lg.newMesh(4, "fan", "stream")
  local v = { {0,0,0,0,1,1,1,1} }
  for i = 0, 32 do local a = i/32*TAU; v[#v+1] = { cos(a), sin(a), 0, 0, 1,1,1,0 } end
  halo = lg.newMesh(v, "fan", "static")
  resize()
  reset()
  music, calmMusic = buildMusic(false), buildMusic(true)
end
love.resize = resize

function love.update(dt)
  dt = min(.033, dt)
  for i = #timers, 1, -1 do
    local tm = timers[i]; tm.t = tm.t-dt
    if tm.t <= 0 then table.remove(timers, i); tm.fn() end
  end
  update(dt)
  local want = state == "finale" and calmMusic or music
  local other = want == music and calmMusic or music
  if other:isPlaying() then other:stop() end
  if muted then want:pause() elseif not want:isPlaying() then want:play() end
end

function love.draw()
  lg.push(); lg.scale(SC); draw(); lg.pop()
end

local KEYS = { left="left", right="right", up="up", down="down", space="up", ["return"]="ok" }
function love.keypressed(k)
  if k == "escape" then love.event.quit() return end
  if k == "m" then muted = not muted; save(); if muted then love.audio.stop() end return end
  if KEYS[k] then act(KEYS[k]) end
end

-- usado só nos testes automáticos
TEST = { hug=hug, fall=fall, solid=solid, chunkAt=chunkAt, start=start, nextLevel=nextLevel, retry=retry }
