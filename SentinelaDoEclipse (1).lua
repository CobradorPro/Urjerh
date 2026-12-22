--[[
	SENTINELA DO ECLIPSE
	Transformação VISUAL E LOCAL (somente você vê). Um único script.
	Versão para executor: cole TUDO (até a linha "FIM DO SCRIPT") e execute.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

-- se o script for executado de novo, remove a execução anterior
local env = (getgenv and getgenv()) or _G
if env.EclipseCleanup then pcall(env.EclipseCleanup) end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GUI_NAME = "EclipseGui"
local RIG_NAME = "EclipseRig_" .. player.UserId
local WALK_SPEED = 8
local INSPECT_TIME = 6

-- evita duplicatas
local oldGui = playerGui:FindFirstChild(GUI_NAME)
if oldGui then oldGui:Destroy() end
local oldRig = workspace:FindFirstChild(RIG_NAME)
if oldRig then oldRig:Destroy() end

local C = {
	obsidian = Color3.fromRGB(24, 26, 38),
	armor = Color3.fromRGB(48, 46, 86),
	armorLight = Color3.fromRGB(74, 70, 126),
	steel = Color3.fromRGB(150, 160, 188),
	steelDark = Color3.fromRGB(70, 76, 100),
	energy = Color3.fromRGB(60, 225, 255),
	violet = Color3.fromRGB(165, 110, 255),
	cloth = Color3.fromRGB(84, 30, 98),
	clothDark = Color3.fromRGB(48, 17, 64),
}

local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local FABRIC = Enum.Material.Fabric

local V = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local PI = math.pi

----------------------------------------------------------------------
-- CONSTRUÇÃO DO PERSONAGEM
-- Coordenadas de projeto: y = 0 no chão, -Z = frente, +X = direita
----------------------------------------------------------------------
local function buildRig(hrp, humanoid)
	local groundOffset = humanoid.HipHeight + hrp.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		groundOffset += 2
	end
	if groundOffset < 1.5 then groundOffset = 3 end

	local S = math.clamp(groundOffset / 3, 0.5, 2.5)
	local base = hrp.CFrame * CF(0, -groundOffset, 0)

	local model = Instance.new("Model")
	model.Name = RIG_NAME

	local rig = { model = model, scale = S, motors = {}, index = {}, visible = {}, count = 0 }
	local bones = {}

	local function toWorld(cf)
		return base * (CF(cf.Position * S) * cf.Rotation)
	end

	local function setup(p)
		p.Anchored = false
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
	end

	-- cria um "osso" invisível no pivô e o liga ao pai com Motor6D
	local function joint(name, parentName, pivot)
		local b = Instance.new("Part")
		b.Name = "Eclipse_" .. name
		setup(b)
		b.Size = V(0.1, 0.1, 0.1)
		b.Transparency = 1
		b.CastShadow = false
		b.CFrame = toWorld(CF(pivot))
		local parent = parentName and bones[parentName] or hrp
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = parent
		m.Part1 = b
		m.C0 = parent.CFrame:ToObjectSpace(b.CFrame)
		m.Parent = b
		b.Parent = model
		bones[name] = b
		rig.count += 1
		rig.index[name] = rig.count
		rig.motors[rig.count] = m
	end

	local function make(bone, className, size, cf, color, material, shape)
		local p = Instance.new(className)
		setup(p)
		if shape then p.Shape = shape end
		p.Size = size * S
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CastShadow = math.max(size.X, size.Y, size.Z) >= 0.7
		p.CFrame = toWorld(cf)
		local w = Instance.new("Weld")
		w.Part0 = bones[bone]
		w.Part1 = p
		w.C0 = bones[bone].CFrame:ToObjectSpace(p.CFrame)
		w.Parent = p
		p.Parent = model
		table.insert(rig.visible, p)
		return p
	end

	local function box(bone, size, cf, color, mat)
		return make(bone, "Part", size, cf, color, mat)
	end

	local function ball(bone, size, cf, color, mat) -- elipsoide
		local p = make(bone, "Part", size, cf, color, mat)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end

	local function orb(bone, pos, d, color, mat)
		return ball(bone, V(d, d, d), CF(pos), color, mat)
	end

	local function drum(bone, size, cf, color, mat) -- cilindro elíptico vertical
		local p = make(bone, "Part", size, cf, color, mat)
		Instance.new("CylinderMesh").Parent = p
		return p
	end

	-- CFrame no meio de a-b, com -Z apontando para b e X para a direita
	local function aim(a, b)
		local look = (b - a).Unit
		local up = Vector3.xAxis:Cross(look)
		if up.Magnitude < 1e-3 then up = Vector3.yAxis end
		up = up.Unit
		local right = look:Cross(up).Unit
		return CFrame.fromMatrix((a + b) / 2, right, up, -look)
	end

	local function rod(bone, a, b, d, color, mat)
		return make(bone, "Part", V((b - a).Magnitude, d, d), aim(a, b) * ANG(0, PI / 2, 0),
			color, mat, Enum.PartType.Cylinder)
	end

	local function blob(bone, a, b, width, depth, color, mat, stretch)
		return ball(bone, V(width, depth, (b - a).Magnitude * (stretch or 1.2)), aim(a, b), color, mat)
	end

	-- losango facetado feito com cunhas (plano XY do cf)
	local function crystal(bone, cf, halfW, top, bottom, thick, color, mat)
		for sx = -1, 1, 2 do
			for sy = -1, 1, 2 do
				local len = sy == 1 and top or bottom
				if len > 0 then
					local vy = V(0, sy, 0)
					local vz = V(-sx, 0, 0)
					local rel = CFrame.fromMatrix(V(sx * halfW / 2, sy * len / 2, 0), vy:Cross(vz), vy, vz)
					make(bone, "WedgePart", V(thick, len, halfW), cf * rel, color, mat)
				end
			end
		end
	end

	local function tip(bone, from, to)
		local d = to - from
		crystal(bone, CF(to + d.Unit * 0.08) * ANG(0, 0, math.atan2(-d.X, d.Y)),
			0.065, 0.2, 0.09, 0.06, C.energy, NEON)
	end

	----------------------------------------------------------------- tronco
	joint("Root", nil, V(0, 3.35, 0))
	joint("Waist", "Root", V(0, 3.6, 0))
	joint("Chest", "Waist", V(0, 4.35, 0))
	joint("Neck", "Chest", V(0, 5.5, 0))
	joint("Gem", "Neck", V(0, 7.35, 0))

	-- quadril, cinturão e placas laterais
	ball("Root", V(1.34, 0.78, 0.84), CF(0, 3.36, 0.02), C.obsidian)
	drum("Root", V(1.42, 0.24, 0.94), CF(0, 3.55, 0.01), C.clothDark, FABRIC)
	drum("Root", V(1.47, 0.06, 0.99), CF(0, 3.69, 0.01), C.steel, METAL)
	drum("Root", V(1.47, 0.06, 0.99), CF(0, 3.42, 0.01), C.steel, METAL)
	crystal("Root", CF(0, 3.55, -0.51), 0.22, 0.2, 0.22, 0.08, C.steel, METAL)
	crystal("Root", CF(0, 3.55, -0.56), 0.1, 0.11, 0.12, 0.06, C.energy, NEON)
	for s = -1, 1, 2 do
		local plate = CF(s * 0.79, 3.1, 0) * ANG(0, 0, s * 0.18)
		box("Root", V(0.12, 0.72, 0.66), plate, C.armor, METAL)
		box("Root", V(0.15, 0.07, 0.7), plate * CF(0, -0.37, 0), C.steel, METAL)
		box("Root", V(0.14, 0.44, 0.05), plate * CF(s * 0.01, 0, -0.1), C.energy, NEON)
		crystal("Root", plate * CF(0, -0.42, 0) * ANG(0, PI / 2, 0), 0.33, 0, 0.3, 0.12, C.armor, METAL)
	end

	-- abdômen blindado
	drum("Waist", V(1.18, 0.95, 0.72), CF(0, 3.98, 0.02), C.obsidian)
	for row = 0, 2 do
		for s = -1, 1, 2 do
			ball("Waist", V(0.43 - row * 0.03, 0.27, 0.24),
				CF(s * 0.215, 4.27 - row * 0.27, -0.33) * ANG(0, -s * 0.2, s * 0.06), C.armorLight, METAL)
		end
	end
	box("Waist", V(0.035, 0.78, 0.06), CF(0, 4.0, -0.4), C.energy, NEON)
	ball("Waist", V(0.7, 0.36, 0.3), CF(0, 3.54, -0.27), C.armor, METAL)
	for s = -1, 1, 2 do
		ball("Waist", V(0.34, 0.9, 0.66), CF(s * 0.53, 4.0, 0) * ANG(0, 0, -s * 0.16), C.armor)
		for i = 0, 2 do
			rod("Waist", V(s * 0.45, 4.3 - i * 0.2, -0.28), V(s * 0.64, 4.4 - i * 0.2, -0.16),
				0.05, C.steelDark, METAL)
		end
	end

	-- peito
	ball("Chest", V(1.86, 1.4, 1.02), CF(0, 4.93, 0.02), C.obsidian)
	ball("Chest", V(1.3, 0.85, 0.86), CF(0, 4.52, 0), C.obsidian)
	drum("Chest", V(0.86, 0.2, 0.74), CF(0, 5.52, 0.02), C.armor, METAL)
	drum("Chest", V(0.9, 0.05, 0.78), CF(0, 5.62, 0.02), C.steel, METAL)
	for s = -1, 1, 2 do
		ball("Chest", V(0.92, 0.56, 0.44), CF(s * 0.43, 5.04, -0.41) * ANG(0, -s * 0.28, s * 0.12), C.armorLight, METAL)
		rod("Chest", V(s * 0.1, 4.8, -0.6), V(s * 0.52, 4.76, -0.58), 0.055, C.steel, METAL)
		rod("Chest", V(s * 0.52, 4.76, -0.58), V(s * 0.86, 5.0, -0.42), 0.055, C.steel, METAL)
		box("Chest", V(0.5, 0.09, 0.16), CF(s * 0.32, 5.4, -0.4) * ANG(0, -s * 0.35, s * 0.3), C.steel, METAL)
		ball("Chest", V(0.86, 0.42, 0.62), CF(s * 0.5, 5.42, 0.07) * ANG(0, 0, -s * 0.38), C.obsidian)
		ball("Chest", V(0.55, 1.05, 0.7), CF(s * 0.65, 4.76, 0.1) * ANG(0, 0, -s * 0.28), C.armor)
		orb("Chest", V(s * 0.64, 5.42, 0.47), 0.22, C.steel, METAL)
		orb("Chest", V(s * 0.64, 5.42, 0.59), 0.09, C.violet, NEON)
	end
	ball("Chest", V(1.45, 1.1, 0.4), CF(0, 4.96, 0.37), C.armor, METAL)
	for i = 0, 3 do
		box("Chest", V(0.14, 0.16, 0.07), CF(0, 4.55 + i * 0.24, 0.55), C.energy, NEON)
	end
	crystal("Chest", CF(0, 4.87, -0.6), 0.19, 0.25, 0.34, 0.1, C.steel, METAL)
	crystal("Chest", CF(0, 4.87, -0.65), 0.11, 0.16, 0.23, 0.08, C.energy, NEON)
	local core = box("Chest", V(0.08, 0.08, 0.08), CF(0, 4.87, -0.72), C.energy, NEON)
	local light = Instance.new("PointLight")
	light.Color = C.energy
	light.Range = 7
	light.Brightness = 1.2
	light.Parent = core

	----------------------------------------------------------------- cabeça
	drum("Neck", V(0.46, 0.45, 0.46), CF(0, 5.62, 0.02), C.obsidian)
	for s = -1, 1, 2 do
		rod("Neck", V(s * 0.24, 5.86, -0.04), V(s * 0.12, 5.52, -0.22), 0.09, C.armor, METAL)
	end
	ball("Neck", V(0.8, 0.94, 0.86), CF(0, 6.04, 0), C.obsidian)
	ball("Neck", V(0.66, 0.74, 0.36), CF(0, 5.96, -0.29), C.steelDark, METAL)
	crystal("Neck", CF(0, 5.71, -0.45), 0.17, 0.08, 0.2, 0.1, C.steel, METAL)
	box("Neck", V(0.05, 0.52, 0.05), CF(0, 6.07, -0.47), C.steel, METAL)
	crystal("Neck", CF(0, 6.3, -0.43), 0.07, 0.13, 0.09, 0.07, C.violet, NEON)
	for s = -1, 1, 2 do
		box("Neck", V(0.25, 0.065, 0.07), CF(s * 0.18, 6.02, -0.47) * ANG(0, 0, s * 0.32), C.energy, NEON)
		box("Neck", V(0.36, 0.08, 0.13), CF(s * 0.2, 6.13, -0.43) * ANG(0, 0, s * 0.32), C.armor, METAL)
		box("Neck", V(0.03, 0.2, 0.04), CF(s * 0.19, 5.83, -0.455) * ANG(0, 0, -s * 0.5), C.energy, NEON)
		ball("Neck", V(0.14, 0.52, 0.46), CF(s * 0.37, 5.92, -0.08), C.armor, METAL)
		orb("Neck", V(s * 0.43, 6.02, 0), 0.17, C.steel, METAL)

		-- galhadas
		local a = V(s * 0.28, 6.36, 0.04)
		local b = V(s * 0.66, 6.68, 0.1)
		local c = V(s * 0.83, 7.08, 0.06)
		local d = V(s * 0.73, 7.52, -0.12)
		local e = V(s * 1.12, 6.86, 0.18)
		local f = V(s * 1.18, 7.36, 0.18)
		orb("Neck", a, 0.2, C.steelDark, METAL)
		rod("Neck", a, b, 0.17, C.steelDark, METAL)
		orb("Neck", b, 0.16, C.steel, METAL)
		rod("Neck", b, c, 0.125, C.steel, METAL)
		orb("Neck", c, 0.12, C.steel, METAL)
		rod("Neck", c, d, 0.085, C.steel, METAL)
		rod("Neck", b, e, 0.085, C.steel, METAL)
		rod("Neck", c, f, 0.07, C.steel, METAL)
		tip("Neck", c, d)
		tip("Neck", b, e)
		tip("Neck", c, f)
	end
	for i = 0, 5 do -- crista
		local th = -0.5 + i * 0.4
		crystal("Neck", CF(0, 6.04 + math.cos(th) * 0.45, math.sin(th) * 0.41) * ANG(th, 0, 0) * ANG(0, PI / 2, 0),
			0.09, 0.24 - i * 0.022, 0.06, 0.06, C.armorLight, METAL)
	end
	crystal("Gem", CF(0, 7.35, 0), 0.14, 0.25, 0.25, 0.07, C.violet, NEON)
	crystal("Gem", CF(0, 7.35, 0) * ANG(0, PI / 2, 0), 0.14, 0.25, 0.25, 0.07, C.violet, NEON)
	orb("Gem", V(0.3, 7.35, 0), 0.07, C.energy, NEON)
	orb("Gem", V(-0.3, 7.35, 0), 0.07, C.energy, NEON)

	----------------------------------------------------------------- braços e pernas
	for s = -1, 1, 2 do
		local p = s == 1 and "R" or "L"
		local sh, el, wr = V(s * 1.22, 5.12, 0), V(s * 1.48, 3.98, 0), V(s * 1.62, 2.86, 0)
		local shoulder, elbow, wrist = p .. "Shoulder", p .. "Elbow", p .. "Wrist"
		joint(shoulder, "Chest", sh)
		joint(elbow, shoulder, el)
		joint(wrist, elbow, wr)

		-- braço
		ball(shoulder, V(0.7, 0.74, 0.76), CF(s * 1.28, 5.0, 0), C.obsidian)
		blob(shoulder, sh, el, 0.5, 0.54, C.obsidian)
		ball(shoulder, V(0.42, 0.68, 0.4), CF(s * 1.33, 4.52, -0.13) * ANG(0, 0, s * 0.22), C.armor)
		ball(shoulder, V(0.4, 0.74, 0.36), CF(s * 1.4, 4.5, 0.15) * ANG(0, 0, s * 0.22), C.armor)
		drum(shoulder, V(0.52, 0.09, 0.56), CF(s * 1.44, 4.18, 0) * ANG(0, 0, s * 0.22), C.steel, METAL)

		-- ombreira em camadas
		ball(shoulder, V(1.02, 0.54, 1.02), CF(s * 1.37, 5.4, 0) * ANG(0, 0, -s * 0.3), C.armorLight, METAL)
		ball(shoulder, V(0.92, 0.42, 0.94), CF(s * 1.5, 5.18, 0) * ANG(0, 0, -s * 0.5), C.armor, METAL)
		ball(shoulder, V(0.78, 0.32, 0.84), CF(s * 1.58, 4.97, 0) * ANG(0, 0, -s * 0.7), C.armorLight, METAL)
		rod(shoulder, V(s * 0.98, 5.48, -0.46), V(s * 1.42, 5.36, -0.53), 0.06, C.steel, METAL)
		rod(shoulder, V(s * 1.42, 5.36, -0.53), V(s * 1.82, 5.06, -0.36), 0.06, C.steel, METAL)
		crystal(shoulder, CF(s * 1.6, 5.64, 0) * ANG(0, 0, -s * 0.85), 0.11, 0.62, 0.2, 0.12, C.steel, METAL)
		crystal(shoulder, CF(s * 1.3, 5.66, 0.18) * ANG(0, 0, -s * 0.45), 0.08, 0.42, 0.15, 0.1, C.steelDark, METAL)
		orb(shoulder, V(s * 1.42, 5.38, -0.52), 0.15, C.energy, NEON)

		-- antebraço e manopla
		orb(elbow, el, 0.42, C.steelDark, METAL)
		blob(elbow, el, wr, 0.42, 0.46, C.obsidian, nil, 1.15)
		local g = CF(s * 1.565, 3.3, 0) * ANG(0, 0, s * 0.124)
		drum(elbow, V(0.52, 0.68, 0.56), g, C.armor, METAL)
		drum(elbow, V(0.57, 0.07, 0.61), g * CF(0, 0.36, 0), C.steel, METAL)
		drum(elbow, V(0.55, 0.07, 0.59), g * CF(0, -0.36, 0), C.steel, METAL)
		crystal(elbow, CF(s * 1.565, 3.32, -0.31), 0.13, 0.25, 0.25, 0.07, C.steel, METAL)
		crystal(elbow, CF(s * 1.565, 3.32, -0.35), 0.07, 0.16, 0.16, 0.06, C.energy, NEON)
		crystal(elbow, CF(s * 1.55, 3.82, 0.3) * ANG(0.8, 0, 0) * ANG(0, PI / 2, 0), 0.11, 0.55, 0.14, 0.09, C.armorLight, METAL)
		box(elbow, V(0.04, 0.5, 0.05), g * CF(s * 0.265, 0, 0), C.energy, NEON)

		-- mão com dedos articulados
		drum(wrist, V(0.36, 0.14, 0.4), CF(wr), C.steel, METAL)
		ball(wrist, V(0.25, 0.46, 0.46), CF(s * 1.65, 2.66, 0), C.obsidian)
		ball(wrist, V(0.1, 0.3, 0.42), CF(s * 1.76, 2.66, 0), C.armorLight, METAL)
		local lengths = { 0.3, 0.35, 0.33, 0.26 }
		for i = 1, 4 do
			local name = p .. "F" .. i
			local z = -0.165 + (i - 1) * 0.11
			local len = lengths[i]
			local k = V(s * 1.66, 2.5, z)
			local m = V(s * 1.66, 2.5 - len * 0.58, z)
			local t = V(s * 1.62, 2.5 - len, z)
			joint(name, wrist, k)
			orb(name, k, 0.11, C.steelDark, METAL)
			rod(name, k, m, 0.095, C.obsidian)
			orb(name, m, 0.095, C.steel, METAL)
			rod(name, m, t, 0.08, C.obsidian)
			ball(name, V(0.075, 0.13, 0.08), CF(t), C.steel, METAL)
		end
		local thumb = p .. "T"
		local t0, t1, t2 = V(s * 1.62, 2.72, -0.18), V(s * 1.56, 2.55, -0.3), V(s * 1.52, 2.4, -0.31)
		joint(thumb, wrist, t0)
		rod(thumb, t0, t1, 0.12, C.obsidian)
		orb(thumb, t1, 0.11, C.steel, METAL)
		rod(thumb, t1, t2, 0.09, C.obsidian)
		orb(thumb, t2, 0.09, C.steel, METAL)

		-- perna
		local hp, kn, an = V(s * 0.46, 3.25, 0), V(s * 0.56, 1.85, 0), V(s * 0.64, 0.45, 0)
		local hip, knee, ankle = p .. "Hip", p .. "Knee", p .. "Ankle"
		joint(hip, "Root", hp)
		joint(knee, hip, kn)
		joint(ankle, knee, an)

		orb(hip, hp, 0.62, C.obsidian)
		blob(hip, hp, kn, 0.66, 0.72, C.obsidian, nil, 1.15)
		ball(hip, V(0.48, 1.05, 0.36), CF(s * 0.52, 2.64, -0.23), C.armor, METAL)
		ball(hip, V(0.26, 0.98, 0.54), CF(s * 0.79, 2.68, 0), C.armorLight, METAL)
		ball(hip, V(0.46, 0.95, 0.34), CF(s * 0.52, 2.62, 0.23), C.armor)
		box(hip, V(0.04, 0.6, 0.04), CF(s * 0.52, 2.64, -0.41), C.energy, NEON)

		orb(knee, kn, 0.46, C.steelDark, METAL)
		ball(knee, V(0.44, 0.46, 0.28), CF(s * 0.56, 1.88, -0.27), C.steel, METAL)
		crystal(knee, CF(s * 0.56, 2.03, -0.4) * ANG(-0.45, 0, 0), 0.12, 0.3, 0.14, 0.09, C.armorLight, METAL)
		blob(knee, kn, an, 0.48, 0.54, C.obsidian, nil, 1.12)
		ball(knee, V(0.44, 0.78, 0.44), CF(s * 0.58, 1.38, 0.13), C.armor)
		ball(knee, V(0.48, 1.12, 0.32), CF(s * 0.6, 1.14, -0.17), C.armorLight, METAL)
		rod(knee, V(s * 0.57, 1.66, -0.33), V(s * 0.63, 0.68, -0.31), 0.07, C.steel, METAL)
		drum(knee, V(0.5, 0.15, 0.54), CF(s * 0.635, 0.58, 0), C.steel, METAL)

		ball(ankle, V(0.52, 0.48, 0.6), CF(s * 0.65, 0.33, -0.06), C.armor, METAL)
		ball(ankle, V(0.58, 0.34, 0.96), CF(s * 0.66, 0.19, -0.3), C.obsidian)
		box(ankle, V(0.46, 0.07, 0.78), CF(s * 0.66, 0.05, -0.27), C.steelDark, METAL)
		orb(ankle, V(s * 0.65, 0.19, 0.18), 0.32, C.steelDark, METAL)
		box(ankle, V(0.36, 0.04, 0.05), CF(s * 0.65, 0.5, -0.36), C.energy, NEON)
		for i = -1, 1 do
			local x, z = s * 0.66 + i * 0.17, -0.73 + math.abs(i) * 0.07
			ball(ankle, V(0.18, 0.18, 0.32), CF(x, 0.12, z), C.armorLight, METAL)
			crystal(ankle, CF(x, 0.11, z - 0.17) * ANG(-PI / 2, 0, 0), 0.05, 0.15, 0.05, 0.05, C.steel, METAL)
		end
	end

	----------------------------------------------------------------- tabardo
	joint("Tab1", "Root", V(0, 3.45, -0.57))
	joint("Tab2", "Tab1", V(0, 2.68, -0.59))
	box("Tab1", V(0.56, 0.8, 0.06), CF(0, 3.06, -0.58), C.cloth, FABRIC)
	box("Tab1", V(0.16, 0.76, 0.05), CF(0.1, 3.05, -0.61), C.clothDark, FABRIC)
	box("Tab2", V(0.52, 0.6, 0.055), CF(0, 2.4, -0.59), C.cloth, FABRIC)
	crystal("Tab2", CF(0, 2.11, -0.59), 0.26, 0, 0.36, 0.055, C.cloth, FABRIC)
	crystal("Tab2", CF(0, 2.38, -0.63), 0.1, 0.16, 0.16, 0.05, C.violet, NEON)
	for s = -1, 1, 2 do
		box("Tab1", V(0.05, 0.8, 0.08), CF(s * 0.28, 3.06, -0.58), C.steel, METAL)
		box("Tab2", V(0.05, 0.6, 0.075), CF(s * 0.26, 2.4, -0.59), C.steel, METAL)
	end

	----------------------------------------------------------------- capa com dobras
	joint("Cape1", "Chest", V(0, 5.3, 0.63))
	joint("Cape2", "Cape1", V(0, 4.2, 0.72))
	joint("Cape3", "Cape2", V(0, 3.1, 0.8))

	local function capeSegment(bone, yTop, yBot, wTop, wBot, z, pointed)
		local h = yTop - yBot
		for i = -2, 2 do
			local tx, bx = i * wTop / 5, i * wBot / 5
			local odd = i % 2 ~= 0
			local cf = CF((tx + bx) / 2, (yTop + yBot) / 2, z + (odd and 0.055 or 0))
				* ANG(0, odd and 0.18 * math.sign(i) or 0, math.atan((bx - tx) / h))
			local color = odd and C.clothDark or C.cloth
			box(bone, V(wBot / 5 + 0.03, h + 0.08, 0.055), cf, color, FABRIC)
			if pointed then
				crystal(bone, cf * CF(0, -h / 2 - 0.03, 0), wBot / 10 + 0.015, 0, odd and 0.3 or 0.55, 0.055, color, FABRIC)
				box(bone, V(wBot / 5, 0.045, 0.07), cf * CF(0, -h / 2 + 0.06, 0), C.violet, NEON)
			end
		end
	end
	capeSegment("Cape1", 5.3, 4.2, 1.25, 1.45, 0.66)
	capeSegment("Cape2", 4.2, 3.1, 1.45, 1.65, 0.74)
	capeSegment("Cape3", 3.1, 2.0, 1.65, 1.9, 0.82, true)
	rod("Cape1", V(-0.66, 5.33, 0.66), V(0.66, 5.33, 0.66), 0.13, C.steel, METAL)

	----------------------------------------------------------------- fragmentos flutuantes
	local shards = {
		{ x = 0.8, y = 5.3, z = 1.02, tilt = 0.45, len = 1.75, w = 0.18 },
		{ x = 1.08, y = 4.92, z = 1.08, tilt = 1.15, len = 1.6, w = 0.16 },
		{ x = 1.0, y = 4.45, z = 1.04, tilt = 1.9, len = 1.25, w = 0.14 },
	}
	for s = -1, 1, 2 do
		for i, d in ipairs(shards) do
			local name = (s == 1 and "R" or "L") .. "Shard" .. i
			local pivot = V(s * d.x, d.y, d.z)
			joint(name, "Chest", pivot)
			local cf = CF(pivot) * ANG(0, 0, -s * d.tilt) * CF(0, d.len * 0.48, 0)
			crystal(name, cf, d.w, d.len * 0.62, d.len * 0.38, 0.07, C.armorLight, METAL)
			crystal(name, cf, d.w * 0.46, d.len * 0.45, d.len * 0.24, 0.1, C.energy, NEON)
			orb(name, pivot, 0.15, C.steel, METAL)
		end
	end

	-- contorno estilo anime
	local outline = Instance.new("Highlight")
	outline.FillTransparency = 1
	outline.OutlineColor = Color3.fromRGB(6, 6, 12)
	outline.OutlineTransparency = 0.1
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Parent = model
	rig.outline = outline

	model.Parent = workspace
	return rig
end

----------------------------------------------------------------------
-- MOTOR DE ANIMAÇÃO PROCEDURAL
----------------------------------------------------------------------
local STATES = { "intro", "idle", "walk", "run", "jumpStart", "jump", "fall", "land", "climb", "swim", "sit" }
local RATES = { intro = 14, idle = 7, walk = 10, run = 9, jumpStart = 30, jump = 13, fall = 8, land = 24, climb = 12, swim = 8, sit = 10 }

local function side(p, sign, offset)
	return {
		sign = sign, offset = offset,
		shoulder = p .. "Shoulder", elbow = p .. "Elbow", wrist = p .. "Wrist",
		hip = p .. "Hip", knee = p .. "Knee", ankle = p .. "Ankle",
		fingers = { p .. "F1", p .. "F2", p .. "F3", p .. "F4" }, thumb = p .. "T",
		shards = { p .. "Shard1", p .. "Shard2", p .. "Shard3" },
	}
end
local RIGHT, LEFT = side("R", 1, 0), side("L", -1, PI)
local SIDES = { RIGHT, LEFT }

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function alpha(rate, dt)
	return 1 - math.exp(-rate * dt)
end

local function createAnimator(rig, hrp, humanoid)
	local sin, cos, abs, max, min, clamp = math.sin, math.cos, math.abs, math.max, math.min, math.clamp
	local count, index, S = rig.count, rig.index, rig.scale
	local acc = table.create(count * 6, 0)
	local rng = Random.new()

	local weights, targets = {}, {}
	for _, n in ipairs(STATES) do
		weights[n], targets[n] = 0, 0
	end
	weights.intro = 1

	local W = 1
	local t, phase, climbPhase = 0, 0, 0
	local jumpClock, airTime, peakFall, landClock, impact = 10, 0, 0, 0, 0
	local jumped, running = false, false
	local idleClock, inspectClock, nextInspect, inspect = 0, nil, 3.5, 0
	local capePos, capeVel, open = 0, 0, 0
	local firstPerson = false

	local function add(name, rx, ry, rz, px, py, pz)
		local b = (index[name] - 1) * 6
		acc[b + 1] += (rx or 0) * W
		acc[b + 2] += (ry or 0) * W
		acc[b + 3] += (rz or 0) * W
		acc[b + 4] += (px or 0) * W
		acc[b + 5] += (py or 0) * W
		acc[b + 6] += (pz or 0) * W
	end

	local function read(name, component)
		return acc[(index[name] - 1) * 6 + component]
	end

	local function fingers(sd, curl, wiggle)
		for i, name in ipairs(sd.fingers) do
			add(name, 0, 0, -sd.sign * (curl + wiggle * sin(t * 4.2 + i * 0.9)))
		end
		add(sd.thumb, wiggle * sin(t * 3) * 0.5, 0, -sd.sign * curl * 0.5)
	end

	local POSES = {}

	function POSES.intro()
		add("Root", 0, 0, 0, 0, -0.5, 0)
		add("Waist", -0.2)
		add("Chest", -0.2)
		add("Neck", -0.55)
		for _, sd in ipairs(SIDES) do
			add(sd.shoulder, -0.3, 0, sd.sign * 0.5)
			add(sd.elbow, 0.7)
			add(sd.hip, 0.7, 0, sd.sign * 0.1)
			add(sd.knee, -1.3)
			add(sd.ankle, 0.6, 0, -sd.sign * 0.1)
			fingers(sd, 0.9, 0)
		end
	end

	function POSES.idle()
		local k = inspect
		local br = sin(t * 1.8)
		add("Root", 0, 0, 0, 0, -0.04 + br * 0.01, 0)
		add("Waist", -0.01 - 0.02 * k, -0.06 * k, 0)
		add("Chest", br * 0.022 - 0.04 * k, -0.1 * k, 0, 0, br * 0.025, 0)
		add("Neck",
			-0.05 + sin(t * 0.53) * 0.03 - br * 0.012 - 0.42 * k,
			sin(t * 0.37) * 0.18 * (1 - k) - 0.48 * k,
			sin(t * 0.29) * 0.03 - 0.09 * k)

		-- braço direito: sobe e examina a manopla
		add(RIGHT.shoulder, 0.04 + 0.5 * k, 0.62 * k, 0.07 + br * 0.028 - 0.02 * k)
		add(RIGHT.elbow, 0.2 + 1.35 * k + sin(t * 1.1) * 0.05 * k)
		add(RIGHT.wrist, 0.12 * k, k * sin(t * 1.9) * 0.75, 0)
		add(LEFT.shoulder, 0.04, 0, -0.07 - br * 0.028)
		add(LEFT.elbow, 0.2)

		for _, sd in ipairs(SIDES) do
			add(sd.hip, sd.sign * 0.025, -sd.sign * 0.08, sd.sign * 0.075)
			add(sd.knee, -0.07)
			add(sd.ankle, 0.05, 0, -sd.sign * 0.075)
		end
		fingers(RIGHT, 0.25 + 0.15 * k, 0.04 + 0.32 * k)
		fingers(LEFT, 0.25, 0.04)
	end

	function POSES.walk()
		local s, c2 = sin(phase), cos(phase * 2)
		add("Root", 0, s * 0.09, s * 0.02, 0, (abs(cos(phase)) - 1) * 0.2, 0)
		add("Waist", -0.04, -s * 0.07, 0)
		add("Chest", -0.03 + c2 * 0.02, -s * 0.13, -s * 0.02)
		add("Neck", 0.04 - c2 * 0.018, s * 0.1, 0)
		for _, sd in ipairs(SIDES) do
			local p = phase + sd.offset
			local sp, cp = sin(p), cos(p)
			local hip = sp * 0.52
			local knee = -(0.08 + max(0, cp) * 0.95)
			add(sd.hip, hip, 0, sd.sign * 0.03)
			add(sd.knee, knee)
			add(sd.ankle, -(hip + knee) * 0.8, 0, -sd.sign * 0.03)
			add(sd.shoulder, -sp * 0.42, 0, sd.sign * (0.1 + 0.03 * c2))
			add(sd.elbow, 0.28 + max(0, -sp) * 0.38)
			add(sd.wrist, 0.05)
			fingers(sd, 0.4, 0)
		end
	end

	function POSES.run()
		local s, c2 = sin(phase), cos(phase * 2)
		add("Root", 0, s * 0.14, 0, 0, abs(s) * 0.28 - 0.18, 0)
		add("Waist", -0.17, -s * 0.08, 0)
		add("Chest", -0.15 + c2 * 0.035, -s * 0.24, 0)
		add("Neck", 0.25 - c2 * 0.03, s * 0.16, 0)
		for _, sd in ipairs(SIDES) do
			local p = phase + sd.offset
			local sp, cp = sin(p), cos(p)
			local hip = sp * 0.92 + 0.18
			local knee = -(0.3 + max(0, cp) * 1.55)
			add(sd.hip, hip)
			add(sd.knee, knee)
			add(sd.ankle, -(hip + knee) * 0.45)
			add(sd.shoulder, -sp * 1.05 - 0.08, 0, sd.sign * 0.2)
			add(sd.elbow, 1.3 + max(0, -sp) * 0.3)
			fingers(sd, 0.95, 0)
		end
	end

	function POSES.jumpStart()
		add("Root", 0, 0, 0, 0, -0.55, 0)
		add("Waist", -0.2)
		add("Chest", -0.15)
		add("Neck", 0.22)
		for _, sd in ipairs(SIDES) do
			add(sd.shoulder, -0.65, 0, sd.sign * 0.25)
			add(sd.elbow, 0.55)
			add(sd.hip, 0.8, 0, sd.sign * 0.06)
			add(sd.knee, -1.45)
			add(sd.ankle, 0.65)
			fingers(sd, 0.9, 0)
		end
	end

	function POSES.jump()
		local f = sin(t * 3)
		add("Root", 0, 0, 0, 0, 0.1 + f * 0.03, 0)
		add("Waist", 0.06)
		add("Chest", 0.15)
		add("Neck", -0.1)
		for _, sd in ipairs(SIDES) do
			add(sd.shoulder, -0.25, 0, sd.sign * (0.75 + f * 0.04))
			add(sd.elbow, 0.5)
			add(sd.wrist, -0.25)
			fingers(sd, 0.08, 0.04)
		end
		add(RIGHT.hip, 0.8)
		add(RIGHT.knee, -1.35)
		add(RIGHT.ankle, -0.2)
		add(LEFT.hip, 0.08)
		add(LEFT.knee, -0.35)
		add(LEFT.ankle, -0.4)
	end

	function POSES.fall()
		add("Waist", -0.04)
		add("Chest", -0.06)
		add("Neck", -0.24)
		for _, sd in ipairs(SIDES) do
			add(sd.shoulder, 0.3 + sin(t * 7 + sd.offset) * 0.09, 0, sd.sign * 1.1)
			add(sd.elbow, 0.55)
			fingers(sd, 0.1, 0.06)
		end
		add(RIGHT.hip, 0.45, 0, 0.1)
		add(RIGHT.knee, -0.8)
		add(RIGHT.ankle, 0.1)
		add(LEFT.hip, 0.08, 0, -0.1)
		add(LEFT.knee, -0.5)
		add(LEFT.ankle, -0.15)
	end

	function POSES.land()
		local i = impact
		add("Root", 0, 0, 0, 0, -0.82 * i, 0)
		add("Waist", -0.2 * i)
		add("Chest", -0.18 * i)
		add("Neck", 0.15 * i)
		for _, sd in ipairs(SIDES) do
			add(sd.hip, 0.88 * i, 0, sd.sign * 0.12)
			add(sd.knee, -1.65 * i)
			add(sd.ankle, 0.77 * i, 0, -sd.sign * 0.12)
			add(sd.shoulder, 0.3 * i, 0, sd.sign * (0.15 + 0.5 * i))
			add(sd.elbow, 0.35 + 0.35 * i)
			fingers(sd, 0.2, 0)
		end
	end

	function POSES.climb()
		local s = sin(climbPhase)
		add("Root", 0, 0, 0, 0, abs(s) * 0.12 - 0.06, 0)
		add("Waist", -0.03, s * 0.07, 0)
		add("Chest", -0.04, s * 0.1, s * 0.04)
		add("Neck", 0.2, -s * 0.17, -s * 0.04)
		for _, sd in ipairs(SIDES) do
			local k = s * sd.sign
			add(sd.shoulder, 2.35 + k * 0.48, 0, sd.sign * 0.2)
			add(sd.elbow, 0.75 - k * 0.6)
			add(sd.wrist, 0.3)
			add(sd.hip, 0.7 - k * 0.58, 0, sd.sign * 0.1)
			add(sd.knee, -1.15 + k * 0.6)
			add(sd.ankle, 0.3)
			fingers(sd, 0.75 + k * 0.25, 0)
		end
	end

	function POSES.swim()
		local a = t * 4
		add("Root", -1.0)
		add("Chest", 0.08, sin(a) * 0.15, 0)
		add("Neck", 0.75)
		for _, sd in ipairs(SIDES) do
			local p = a + sd.offset
			add(sd.shoulder, 1.6 + sin(p) * 1.15, 0, sd.sign * (0.35 + max(0, cos(p)) * 0.4))
			add(sd.elbow, 0.35 + max(0, cos(p)) * 0.8)
			add(sd.hip, sin(p * 1.5) * 0.4)
			add(sd.knee, -0.35 - max(0, cos(p * 1.5)) * 0.45)
			add(sd.ankle, -0.5)
			fingers(sd, 0.1, 0)
		end
	end

	function POSES.sit()
		add("Root", 0, 0, 0, 0, -1.2, 0)
		add("Chest", sin(t * 1.8) * 0.02)
		add("Neck", -0.05, sin(t * 0.4) * 0.2, 0)
		for _, sd in ipairs(SIDES) do
			add(sd.hip, 1.53, 0, sd.sign * 0.12)
			add(sd.knee, -1.45)
			add(sd.shoulder, 0.5, 0, sd.sign * 0.12)
			add(sd.elbow, 0.55)
			fingers(sd, 0.45, 0)
		end
	end

	local animator = {}

	animator.stateConnection = humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			jumpClock, jumped = 0, true
		end
	end)

	function animator.step(dt)
		if not hrp.Parent then return end
		dt = min(dt, 1 / 20)
		t += dt
		jumpClock += dt

		-- detecção de estado
		local state = humanoid:GetState()
		local vel = hrp.AssemblyLinearVelocity
		local speed = V(vel.X, 0, vel.Z).Magnitude
		local vy = vel.Y
		local climbing = state == Enum.HumanoidStateType.Climbing
		local swimming = state == Enum.HumanoidStateType.Swimming
		local sitting = humanoid.SeatPart ~= nil or humanoid.Sit
		local grounded = not (climbing or swimming or sitting)
		local inAir = grounded and (state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall)

		if inAir then
			airTime += dt
			peakFall = max(peakFall, -vy)
		else
			if airTime > 0.22 and grounded then
				landClock = 0.28
				impact = clamp(peakFall / 70, 0.45, 1)
			end
			airTime, peakFall = 0, 0
			if jumpClock > 0.2 then jumped = false end
		end
		landClock = max(0, landClock - dt)

		if running then
			running = speed > 10
		else
			running = speed > 11.5
		end

		local main
		if sitting then
			main = "sit"
		elseif climbing then
			main = "climb"
		elseif swimming then
			main = "swim"
		elseif inAir and (jumped or airTime > 0.18) then
			if jumped and jumpClock < 0.11 then
				main = "jumpStart"
			elseif jumped and vy > -6 then
				main = "jump"
			else
				main = "fall"
			end
		elseif speed > 0.8 then
			main = running and "run" or "walk"
		else
			main = "idle"
		end

		for _, n in ipairs(STATES) do targets[n] = 0 end
		if landClock > 0 and (main == "idle" or main == "walk" or main == "run") then
			if main == "idle" then
				targets.land = 1
			else
				targets.land, targets[main] = 0.45, 0.55
			end
		elseif main == "idle" and t < 0.7 then
			targets.intro = 1
		else
			targets[main] = 1
		end

		-- sequência de inspeção (só parado de verdade)
		if main == "idle" and landClock <= 0 and t > 1 then
			idleClock += dt
			if not inspectClock and idleClock >= nextInspect then inspectClock = 0 end
		else
			idleClock, inspectClock = 0, nil
		end
		local inspectGoal = 0
		if inspectClock then
			inspectClock += dt
			inspectGoal = smooth(inspectClock / 1.4) * smooth((INSPECT_TIME - inspectClock) / 1.4)
			if inspectClock >= INSPECT_TIME then
				inspectClock, idleClock = nil, 0
				nextInspect = rng:NextNumber(6, 11)
			end
		end
		inspect += (inspectGoal - inspect) * alpha(9, dt)

		-- fases dos ciclos
		local runShare = weights.run / (weights.walk + weights.run + 1e-5)
		if speed > 0.8 then
			phase = (phase + speed * dt * (0.95 - 0.33 * runShare) / S) % (PI * 2)
		end
		if climbing then
			climbPhase = (climbPhase + vy * dt * 0.9 / S) % (PI * 2)
		end

		-- mistura ponderada das poses
		local total = 0
		for _, n in ipairs(STATES) do
			weights[n] += (targets[n] - weights[n]) * alpha(RATES[n], dt)
			total += weights[n]
		end
		for i = 1, count * 6 do acc[i] = 0 end
		for _, n in ipairs(STATES) do
			if weights[n] > 0.001 then
				W = weights[n] / total
				POSES[n]()
			end
		end

		-- movimento secundário
		W = 1
		local turn = hrp.AssemblyAngularVelocity.Y
		local fwd = clamp(speed / 18, 0, 1)
		add("Neck", 0, clamp(turn * 0.06, -0.3, 0.3) * (1 - inspect), 0)
		add("Waist", 0, 0, clamp(turn * 0.03, -0.14, 0.14) * weights.run)

		local rightHip, leftHip = read(RIGHT.hip, 1), read(LEFT.hip, 1)
		local legFront = max(0, rightHip, leftHip)
		local legBack = max(0, -min(rightHip, leftHip))
		add("Tab1", legFront * 0.95 + sin(t * 2) * 0.015)
		add("Tab2", -legFront * 0.3 + sin(t * 2 - 1) * 0.03 + fwd * 0.12)

		local flare = fwd * 0.75 + clamp(-vy / 55, 0, 1) * 0.9
		capeVel += ((flare - capePos) * 40 - capeVel * 8) * dt
		capePos = clamp(capePos + capeVel * dt, -0.2, 1.4)
		local sway = clamp(turn * 0.05, -0.25, 0.25)
		add("Cape1", -(0.06 + capePos * 0.55 + legBack * 0.35) + sin(t * 1.8) * 0.025, 0, sway * 0.5)
		add("Cape2", -capePos * 0.3 + sin(t * 1.8 - 0.9) * 0.04 + sin(phase * 2 - 1) * 0.07 * fwd, 0, sway * 0.4)
		add("Cape3", -capePos * 0.2 + sin(t * 1.8 - 1.8) * 0.06 + sin(phase * 2 - 2) * 0.12 * fwd, 0, sway * 0.4)

		local openGoal = inspect * 0.35
		if main == "jump" or main == "jumpStart" then
			openGoal = 1
		elseif main == "fall" then
			openGoal = 0.8
		elseif main == "run" then
			openGoal = 0.45
		end
		open += (openGoal - open) * alpha(6, dt)
		for _, sd in ipairs(SIDES) do
			for i, name in ipairs(sd.shards) do
				local bob = sin(t * 1.5 + i * 0.9 + sd.offset * 0.15)
				local move = sin(phase * 2 - i * 0.6) * fwd * 0.08
				local climb = sin(climbPhase - i * 0.5) * weights.climb * 0.12
				add(name,
					open * 0.1 + move * 0.5,
					-sd.sign * (open * 0.22 + fwd * 0.3),
					sd.sign * (open * (2 - i) * 0.24 + bob * 0.05 + move + climb),
					sd.sign * open * 0.08, bob * 0.055, open * 0.08)
			end
		end
		add("Gem", 0, (t * 1.3) % (PI * 2), 0, 0, sin(t * 2) * 0.07, 0)

		-- aplica nas juntas
		for i = 1, count do
			local b = (i - 1) * 6
			rig.motors[i].Transform = CF(acc[b + 4] * S, acc[b + 5] * S, acc[b + 6] * S)
				* ANG(acc[b + 1], acc[b + 2], acc[b + 3])
		end

		-- esconde em primeira pessoa
		local camera = workspace.CurrentCamera
		if camera then
			local fp = (camera.CFrame.Position - camera.Focus.Position).Magnitude < 1.1
			if fp ~= firstPerson then
				firstPerson = fp
				for _, p in ipairs(rig.visible) do
					p.LocalTransparencyModifier = fp and 1 or 0
				end
				rig.outline.Enabled = not fp
			end
		end
	end

	return animator
end

----------------------------------------------------------------------
-- TRANSFORMAÇÃO
----------------------------------------------------------------------
local function hideCharacter(character)
	local saved = {}

	local function hide(inst)
		if saved[inst] or inst:FindFirstAncestorOfClass("Tool") then return end
		if inst:IsA("BasePart") or inst:IsA("Decal") then
			saved[inst] = { "Transparency", inst.Transparency }
			inst.Transparency = 1
		elseif inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Fire")
			or inst:IsA("Smoke") or inst:IsA("Sparkles") then
			saved[inst] = { "Enabled", inst.Enabled }
			inst.Enabled = false
		end
	end

	for _, d in ipairs(character:GetDescendants()) do hide(d) end
	local connection = character.DescendantAdded:Connect(hide)

	return function()
		connection:Disconnect()
		for inst, info in pairs(saved) do
			if inst.Parent then
				inst[info[1]] = info[2]
			end
		end
		table.clear(saved)
	end
end

local showError -- definido junto da interface

local session = nil
local wantTransform = false
local walkMode = false

local function applySpeed()
	if not session then return end
	local humanoid = session.humanoid
	if walkMode then
		session.savedSpeed = session.savedSpeed or humanoid.WalkSpeed
		humanoid.WalkSpeed = WALK_SPEED
	elseif session.savedSpeed then
		humanoid.WalkSpeed = session.savedSpeed
		session.savedSpeed = nil
	end
end

local function stopSession()
	local s = session
	if not s then return end
	session = nil
	for _, c in ipairs(s.connections) do c:Disconnect() end
	if s.humanoid.Parent then
		if s.savedSpeed then s.humanoid.WalkSpeed = s.savedSpeed end
		s.humanoid.DisplayDistanceType = s.savedDisplay
	end
	s.restoreVisibility()
	s.model:Destroy()
end

local function startSession()
	if session then return true end
	local character = player.Character
	if not character or not character:IsDescendantOf(workspace) then return false end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp or humanoid.Health <= 0 then return false end

	local rig = buildRig(hrp, humanoid)
	local animator = createAnimator(rig, hrp, humanoid)

	session = {
		humanoid = humanoid,
		model = rig.model,
		savedDisplay = humanoid.DisplayDistanceType,
		restoreVisibility = hideCharacter(character),
		connections = { animator.stateConnection },
	}
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local reported = false
	table.insert(session.connections, RunService.PreSimulation:Connect(function(dt)
		local ok, err = pcall(animator.step, dt)
		if not ok and not reported then
			reported = true
			showError(err)
		end
	end))
	table.insert(session.connections, humanoid.Died:Connect(stopSession))
	applySpeed()
	return true
end

local function effectPart(size, cf, color, goal, duration)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = NEON
	p.Color = color
	p.Transparency = 0.2
	p.Size = size
	p.CFrame = cf
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(p, duration + 0.1)
	return p
end

local function burst()
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local pos = hrp.Position
	local sphere = effectPart(Vector3.one, CF(pos), C.violet, { Size = Vector3.one * 11, Transparency = 1 }, 0.45)
	sphere.Shape = Enum.PartType.Ball
	for i = 1, 12 do
		local cf = CF(pos) * ANG(0, i / 12 * PI * 2, 0) * CF(0, -2.5, -1.6)
		effectPart(V(0.18, 1.4, 0.18), cf, i % 2 == 0 and C.energy or C.violet,
			{ CFrame = cf * CF(0, 6, -1.8), Transparency = 1 }, 0.7)
	end
end

----------------------------------------------------------------------
-- INTERFACE
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = GUI_NAME
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999

local holder = Instance.new("Frame")
holder.AnchorPoint = Vector2.new(1, 0)
holder.Position = UDim2.new(1, -16, 0.18, 0)
holder.Size = UDim2.fromOffset(196, 124)
holder.BackgroundTransparency = 1
holder.Parent = gui

local uiScale = Instance.new("UIScale")
uiScale.Parent = holder

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.Parent = parent
	return s
end

local GOLD = Color3.fromRGB(232, 190, 92)

local function makeButton(y, height, text, textSize)
	local button = Instance.new("TextButton")
	button.Position = UDim2.fromOffset(0, y)
	button.Size = UDim2.new(1, 0, 0, height)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Text = ""
	button.ZIndex = 2
	button.Parent = holder
	corner(button, 14)
	stroke(button, GOLD, 2)

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromRGB(46, 30, 74), Color3.fromRGB(12, 10, 22))
	gradient.Parent = button

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(34, 0)
	label.Size = UDim2.new(1, -42, 1, 0)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = textSize
	label.TextColor3 = Color3.fromRGB(250, 238, 205)
	label.Text = text
	label.ZIndex = 3
	label.Parent = button

	-- símbolo sobrenatural (dois losangos)
	for i, size in ipairs({ 18, 7 }) do
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.new(0, 24, 0.5, 0)
		d.Size = UDim2.fromOffset(size, size)
		d.Rotation = 45
		d.BorderSizePixel = 0
		d.BackgroundColor3 = i == 1 and Color3.fromRGB(20, 14, 34) or C.energy
		d.ZIndex = 3 + i
		d.Parent = button
		if i == 1 then stroke(d, GOLD, 1.5) end
	end

	return button, label
end

local glow = Instance.new("Frame")
glow.Size = UDim2.new(1, 0, 0, 64)
glow.BackgroundTransparency = 1
glow.Parent = holder
corner(glow, 14)
local glowStroke = stroke(glow, GOLD, 8, 0.65)
TweenService:Create(glowStroke, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	{ Transparency = 0.93 }):Play()

local mainButton, mainLabel = makeButton(0, 64, "TRANSFORM", 19)
local speedButton, speedLabel = makeButton(76, 46, "SPEED: RUN", 14)
speedButton.Visible = false

local errorLabel = Instance.new("TextLabel")
errorLabel.AnchorPoint = Vector2.new(0.5, 0)
errorLabel.Position = UDim2.new(0.5, 0, 0, 8)
errorLabel.Size = UDim2.new(0.8, 0, 0, 70)
errorLabel.BackgroundColor3 = Color3.fromRGB(60, 12, 24)
errorLabel.TextColor3 = Color3.new(1, 1, 1)
errorLabel.Font = Enum.Font.Code
errorLabel.TextSize = 14
errorLabel.TextWrapped = true
errorLabel.Visible = false
errorLabel.Parent = gui
corner(errorLabel, 10)

showError = function(message)
	warn("[Eclipse] " .. tostring(message))
	errorLabel.Text = "ERRO (mande um print): " .. tostring(message)
	errorLabel.Visible = true
end

local function updateUI()
	mainLabel.Text = wantTransform and "RESTORE" or "TRANSFORM"
	speedButton.Visible = wantTransform
	speedLabel.Text = walkMode and "SPEED: WALK" or "SPEED: RUN"
end

local viewportConnection
local function watchViewport()
	if viewportConnection then viewportConnection:Disconnect() end
	local camera = workspace.CurrentCamera
	if not camera then return end
	local function rescale()
		local size = camera.ViewportSize
		uiScale.Scale = math.clamp(math.min(size.X, size.Y) / 600, 0.75, 1.2)
	end
	viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()
end

local globalConnections = {}
table.insert(globalConnections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchViewport))
watchViewport()
gui.Parent = playerGui

local busy = false
mainButton.Activated:Connect(function()
	if busy then return end
	busy = true
	errorLabel.Visible = false
	if wantTransform then
		wantTransform, walkMode = false, false
		burst()
		stopSession()
	else
		local ok, result = pcall(startSession)
		if ok and result then
			wantTransform = true
			burst()
		elseif ok then
			showError("personagem ainda não carregou, toque de novo")
		else
			showError(result)
			stopSession()
			local orphan = workspace:FindFirstChild(RIG_NAME)
			if orphan then orphan:Destroy() end
		end
	end
	updateUI()
	task.delay(0.6, function()
		busy = false
	end)
end)

speedButton.Activated:Connect(function()
	walkMode = not walkMode
	applySpeed()
	updateUI()
end)

----------------------------------------------------------------------
-- RESPAWN E LIMPEZA
----------------------------------------------------------------------
table.insert(globalConnections, player.CharacterRemoving:Connect(stopSession))
table.insert(globalConnections, player.CharacterAdded:Connect(function(character)
	stopSession()
	if not wantTransform then return end
	if not character:WaitForChild("Humanoid", 10) then return end
	if not character:WaitForChild("HumanoidRootPart", 10) then return end
	task.wait(0.4)
	if wantTransform and player.Character == character then
		startSession()
	end
end))

env.EclipseCleanup = function()
	wantTransform = false
	stopSession()
	for _, c in ipairs(globalConnections) do c:Disconnect() end
	if viewportConnection then viewportConnection:Disconnect() end
	gui:Destroy()
end

print("[Eclipse] carregado")
-- FIM DO SCRIPT
