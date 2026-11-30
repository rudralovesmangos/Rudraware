repeat
task.wait()
until game:IsLoaded()

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local Workspace        = game:GetService("Workspace")
local CoreGui          = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local Debris           = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Stats            = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local Camera      = Workspace.CurrentCamera

local CONFIG = {
    ToggleKey               = Enum.KeyCode.RightShift,
    LoopTPHeight            = 5,
    ForcefieldCheckInterval = 0.1,
    TargetRecheckInterval   = 0.25,
    MinDelay                = 0.001,
    MaxDelay                = 0.1,
    MaxPowerDelay           = 1e-23,

    AimbotWeapons           = {
        "handgun", "pistol", "glock", "m1911", "deagle",
        "sniper", "shotgun", "bow", "revolver",
    },

    ShootSoundId            = "rbxassetid://16537449730",
    KillSoundId             = "rbxassetid://7755491383",

    SilentAimPriority       = Enum.RenderPriority.Camera.Value + 1,
    AimPointOffset          = Vector3.new(0, 0, 0),
    HeadSmoothness          = 0,
    HoldAfterShotFrames     = 1,

    VoidTweenTime           = 0.05,
    VoidReturnTime          = 0.05,
    VoidCoord               = 1e12,

    KnifeBackOffset         = 4,
    KnifeHeightOffset       = 2.5,
}

local RagebotEnabled   = false
local VoidSpamEnabled  = false
local SavedCFrame      = nil
local CurrentTarget    = nil
local LoopTPConnection = nil
local IsShooting       = false
local Power            = 976
local ammoConn         = nil
local lastKnownAmmo    = nil
local lastHookedGun    = nil
local lastKillPlayedFor = nil
local lastShootSoundTime = 0
local lastNotifTime     = 0

local AtSavedPosition   = false
local PendingReturn     = false

local TargetMode       = "duel"

local SilentAimActive   = false
local SilentAimTarget   = nil
local SilentAimBindName = "RudrawareSilentAim"
local HoldFramesLeft    = 0

local VoidLoopActive    = false
local VoidTween         = nil
local VoidReturning     = false

local WalkSpeedEnabled  = false
local WalkSpeedValue    = 16
local InfJumpEnabled    = false
local JumpPowerValue    = 50
local NoclipEnabled     = false
local CharLoopConnection = nil
local JumpRequestConn    = nil

local notifStack        = {}
local NOTIF_HEIGHT      = 26
local NOTIF_GAP         = 4
local NOTIF_MAX         = 6
local NOTIF_COOLDOWN    = 0.03
local NOTIF_LIFETIME    = 0.8

local ourSoundIds = {
    [CONFIG.ShootSoundId] = true,
    [CONFIG.KillSoundId]  = true,
}

local mutedSounds = setmetatable({}, { __mode = "k" })

local COLORS = {
    Background   = Color3.fromRGB(0, 0, 0),
    Panel        = Color3.fromRGB(0, 0, 0),
    PanelDark    = Color3.fromRGB(0, 0, 0),
    Accent       = Color3.fromRGB(0, 0, 0),
    AccentHover  = Color3.fromRGB(22, 22, 22),
    Stroke       = Color3.fromRGB(45, 45, 45),
    StrokeActive = Color3.fromRGB(130, 130, 130),
    Text         = Color3.fromRGB(255, 255, 255),
    TextDim      = Color3.fromRGB(160, 160, 160),
    Logo         = Color3.fromRGB(40, 80, 160),
}
local FONT = Enum.Font.Code

local old = CoreGui:FindFirstChild("RudrawareUI")
if old then old:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RudrawareUI"
ScreenGui.IgnoreGuiInset = true
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999
pcall(function() ScreenGui.Parent = CoreGui end)
if not ScreenGui.Parent then
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local function addCorner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 6)
    c.Parent = parent
    return c
end
local function addStroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or COLORS.Stroke
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

local function makeDraggable(frame, handle)
    handle = handle or frame
    local dragging, dragStart, startPos = false, nil, nil
    local locked = false
    handle.InputBegan:Connect(function(input)
        if locked then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    return function(setLocked) locked = setLocked end
end

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Name = "ToggleBtn"
ToggleBtn.Size = UDim2.new(0, 90, 0, 30)
ToggleBtn.Position = UDim2.new(0, 20, 0, 20)
ToggleBtn.BackgroundColor3 = COLORS.PanelDark
ToggleBtn.Text = "TOGGLE"
ToggleBtn.TextColor3 = COLORS.Text
ToggleBtn.Font = FONT
ToggleBtn.TextSize = 14
ToggleBtn.AutoButtonColor = false
ToggleBtn.ZIndex = 10
ToggleBtn.Parent = ScreenGui
addCorner(ToggleBtn, 6)
addStroke(ToggleBtn, COLORS.Stroke, 1)

local LockBtn = Instance.new("TextButton")
LockBtn.Name = "LockBtn"
LockBtn.Size = UDim2.new(0, 90, 0, 30)
LockBtn.Position = UDim2.new(0, 20, 0, 58)
LockBtn.BackgroundColor3 = COLORS.PanelDark
LockBtn.Text = "UNLOCKED"
LockBtn.TextColor3 = COLORS.Text
LockBtn.Font = FONT
LockBtn.TextSize = 14
LockBtn.AutoButtonColor = false
LockBtn.ZIndex = 10
LockBtn.Parent = ScreenGui
addCorner(LockBtn, 6)
addStroke(LockBtn, COLORS.Stroke, 1)

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(1, -40, 1, -40)
MainFrame.Position = UDim2.new(0, 20, 0, 20)
MainFrame.BackgroundColor3 = COLORS.Background
MainFrame.BorderSizePixel = 0
MainFrame.Parent = ScreenGui
addCorner(MainFrame, 8)
addStroke(MainFrame, COLORS.Stroke, 1)

local setMainLocked = makeDraggable(MainFrame)

local TopBar = Instance.new("Frame")
TopBar.Name = "TopBar"
TopBar.Size = UDim2.new(1, 0, 0, 36)
TopBar.BackgroundColor3 = COLORS.PanelDark
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame
addCorner(TopBar, 8)
local TopBarPatch = Instance.new("Frame")
TopBarPatch.Size = UDim2.new(1, 0, 0, 12)
TopBarPatch.Position = UDim2.new(0, 0, 1, -12)
TopBarPatch.BackgroundColor3 = COLORS.PanelDark
TopBarPatch.BorderSizePixel = 0
TopBarPatch.Parent = TopBar
makeDraggable(MainFrame, TopBar)

local Title = Instance.new("TextLabel")
Title.Name = "Title"
Title.Size = UDim2.new(1, -60, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "Rudraware"
Title.TextColor3 = COLORS.Text
Title.Font = FONT
Title.TextSize = 18
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TopBar

local LogoFrame = Instance.new("Frame")
LogoFrame.Name = "LogoFrame"
LogoFrame.Size = UDim2.new(0, 44, 0, 44)
LogoFrame.Position = UDim2.new(0, 16, 0, 44)
LogoFrame.BackgroundTransparency = 1
LogoFrame.Parent = MainFrame

local LogoText = Instance.new("TextLabel")
LogoText.Size = UDim2.new(1, 0, 1, 0)
LogoText.BackgroundTransparency = 1
LogoText.Text = "R"
LogoText.TextColor3 = COLORS.Logo
LogoText.Font = FONT
LogoText.TextSize = 44
LogoText.TextXAlignment = Enum.TextXAlignment.Center
LogoText.TextYAlignment = Enum.TextYAlignment.Center
LogoText.Parent = LogoFrame

local SectionBar = Instance.new("ScrollingFrame")
SectionBar.Name = "SectionBar"
SectionBar.Size = UDim2.new(1, -32, 0, 36)
SectionBar.Position = UDim2.new(0, 16, 0, 96)
SectionBar.BackgroundColor3 = COLORS.PanelDark
SectionBar.BorderSizePixel = 0
SectionBar.CanvasSize = UDim2.new(0, 0, 0, 0)
SectionBar.AutomaticCanvasSize = Enum.AutomaticSize.X
SectionBar.ScrollBarThickness = 3
SectionBar.ScrollBarImageColor3 = COLORS.Stroke
SectionBar.ScrollBarImageTransparency = 0.4
SectionBar.ScrollingDirection = Enum.ScrollingDirection.X
SectionBar.ClipsDescendants = true
SectionBar.Parent = MainFrame
addCorner(SectionBar, 6)
addStroke(SectionBar, COLORS.Stroke, 1)

local SectionLayout = Instance.new("UIListLayout")
SectionLayout.FillDirection = Enum.FillDirection.Horizontal
SectionLayout.Padding = UDim.new(0, 4)
SectionLayout.SortOrder = Enum.SortOrder.LayoutOrder
SectionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
SectionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
SectionLayout.Parent = SectionBar

local SectionPadding = Instance.new("UIPadding")
SectionPadding.PaddingLeft = UDim.new(0, 6)
SectionPadding.PaddingRight = UDim.new(0, 6)
SectionPadding.PaddingTop = UDim.new(0, 4)
SectionPadding.PaddingBottom = UDim.new(0, 4)
SectionPadding.Parent = SectionBar

local ContentArea = Instance.new("Frame")
ContentArea.Name = "ContentArea"
ContentArea.Size = UDim2.new(1, -32, 1, -148)
ContentArea.Position = UDim2.new(0, 16, 0, 140)
ContentArea.BackgroundColor3 = COLORS.Panel
ContentArea.BackgroundTransparency = 0
ContentArea.BorderSizePixel = 0
ContentArea.ClipsDescendants = true
ContentArea.Parent = MainFrame
addCorner(ContentArea, 6)
addStroke(ContentArea, COLORS.Stroke, 1)

local ContentTitle = Instance.new("TextLabel")
ContentTitle.Name = "ContentTitle"
ContentTitle.Size = UDim2.new(1, -20, 0, 28)
ContentTitle.Position = UDim2.new(0, 10, 0, 8)
ContentTitle.BackgroundTransparency = 1
ContentTitle.Text = ""
ContentTitle.TextColor3 = COLORS.Text
ContentTitle.Font = FONT
ContentTitle.TextSize = 16
ContentTitle.TextXAlignment = Enum.TextXAlignment.Left
ContentTitle.Parent = ContentArea

local ContentBody = Instance.new("ScrollingFrame")
ContentBody.Name = "ContentBody"
ContentBody.Size = UDim2.new(1, -20, 1, -50)
ContentBody.Position = UDim2.new(0, 10, 0, 42)
ContentBody.BackgroundTransparency = 1
ContentBody.BorderSizePixel = 0
ContentBody.CanvasSize = UDim2.new(0, 0, 0, 0)
ContentBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
ContentBody.ScrollBarThickness = 4
ContentBody.ScrollBarImageColor3 = COLORS.Stroke
ContentBody.ScrollBarImageTransparency = 0.3
ContentBody.ScrollingDirection = Enum.ScrollingDirection.Y
ContentBody.ClipsDescendants = true
ContentBody.Parent = ContentArea

local ContentLayout = Instance.new("UIListLayout")
ContentLayout.FillDirection = Enum.FillDirection.Vertical
ContentLayout.Padding = UDim.new(0, 8)
ContentLayout.SortOrder = Enum.SortOrder.LayoutOrder
ContentLayout.Parent = ContentBody

local NotifGui = Instance.new("ScreenGui")
NotifGui.Name = "RudrawareNotifs"
NotifGui.ResetOnSpawn = false
NotifGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
NotifGui.DisplayOrder = 998
pcall(function() NotifGui.Parent = CoreGui end)
if not NotifGui.Parent then
    NotifGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local NotifContainer = Instance.new("Frame")
NotifContainer.Name = "Container"
NotifContainer.BackgroundTransparency = 1
NotifContainer.Size = UDim2.new(0, 160, 0, 600)
NotifContainer.Position = UDim2.new(1, -168, 0.5, -300)
NotifContainer.Parent = NotifGui

local function PushNotification(text)
    local now = tick()
    if now - lastNotifTime < NOTIF_COOLDOWN then return end
    lastNotifTime = now

    if #notifStack >= NOTIF_MAX then
        local oldest = table.remove(notifStack, 1)
        if oldest and oldest.Parent then oldest:Destroy() end
        for i = 1, #notifStack do
            local n = notifStack[i]
            local targetY = (i - 1) * (NOTIF_HEIGHT + NOTIF_GAP)
            TweenService:Create(n, TweenInfo.new(0.08), {
                Position = UDim2.new(0, 0, 0, targetY)
            }):Play()
        end
    end

    local n = Instance.new("Frame")
    n.Name = "Notif"
    n.Size = UDim2.new(0, 160, 0, NOTIF_HEIGHT)
    n.BackgroundColor3 = COLORS.Background
    n.BorderSizePixel = 1
    n.BorderColor3 = COLORS.Stroke
    n.Parent = NotifContainer

    local nc = Instance.new("UICorner")
    nc.CornerRadius = UDim.new(0, 3)
    nc.Parent = n

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -10, 1, 0)
    lbl.Position = UDim2.new(0, 5, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = COLORS.Text
    lbl.TextSize = 13
    lbl.Font = FONT
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = n

    local myIdx = #notifStack + 1
    local myY   = (myIdx - 1) * (NOTIF_HEIGHT + NOTIF_GAP)

    n.Position = UDim2.new(0, 200, 0, myY)
    TweenService:Create(n, TweenInfo.new(0.15), {
        Position = UDim2.new(0, 0, 0, myY)
    }):Play()

    table.insert(notifStack, n)

    task.delay(NOTIF_LIFETIME, function()
        if not n.Parent then return end
        if not table.find(notifStack, n) then return end

        TweenService:Create(n, TweenInfo.new(0.15), {
            Position = UDim2.new(0, 200, 0, n.Position.Y.Offset)
        }):Play()
        task.wait(0.15)
        if n.Parent then n:Destroy() end

        local idx = table.find(notifStack, n)
        if not idx then return end
        table.remove(notifStack, idx)

        for i = idx, #notifStack do
            local other = notifStack[i]
            if other and other.Parent then
                local targetY = (i - 1) * (NOTIF_HEIGHT + NOTIF_GAP)
                TweenService:Create(other, TweenInfo.new(0.12), {
                    Position = UDim2.new(0, 0, 0, targetY)
                }):Play()
            end
        end
    end)
end

local function ClearNotifications()
    for _, n in ipairs(notifStack) do
        if n and n.Parent then n:Destroy() end
    end
    notifStack = {}
end

local function PlaySound(id, volume)
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Volume = volume or 1
    s.Parent = Camera
    s.PlayOnRemove = true
    s:Play()
    Debris:AddItem(s, 1)
end

local function PlayShootSound()
    local now = tick()
    if now - lastShootSoundTime < 0.03 then return end
    lastShootSoundTime = now
    PlaySound(CONFIG.ShootSoundId, 1)
end

local function PlayKillSound()
    PlaySound(CONFIG.KillSoundId, 1)
end

local function MuteSound(inst)
    if not IsShooting then return end
    if not inst:IsA("Sound") then return end
    if mutedSounds[inst] then return end
    local id = inst.SoundId
    if id == "" or ourSoundIds[id] then return end
    mutedSounds[inst] = true
    pcall(function() inst.Volume = 0 end)
end

local function ScanAndMute(root)
    if not root then return end
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("Sound") then MuteSound(d) end
    end
end

local function HookGunSoundMute(char)
    if not char then return end
    char.DescendantAdded:Connect(MuteSound)
end

local function GetDelay()
    if Power >= 1000 then return CONFIG.MaxPowerDelay end
    local t = Power / 1000
    return CONFIG.MaxDelay * (1 - t) ^ 2 + CONFIG.MinDelay
end

local function GetFrameBurst()
    return 15
end

local function GetCooldownScale()
    return 1 - (Power / 1000) * 0.999
end

local DuelController
local function GetDuelController()
    if DuelController then return DuelController end
    local ok, dc = pcall(function()
        return require(LocalPlayer.PlayerScripts.Controllers.DuelController)
    end)
    if ok and dc then DuelController = dc end
    return DuelController
end

local FighterController
local function GetFighterController()
    if FighterController then return FighterController end
    local ok, fc = pcall(function()
        return require(LocalPlayer.PlayerScripts.Controllers.FighterController)
    end)
    if ok and fc then FighterController = fc end
    return FighterController
end

local function IsEnemyDuel(player)
    if not player or player == LocalPlayer then return false end
    local dc = GetDuelController()
    if not dc then return false end
    local myDuel = nil
    local ok, duel = pcall(function() return dc:GetDuel(LocalPlayer) end)
    if not ok or not duel then return false end
    myDuel = duel
    local myDueler = duel.LocalDueler
    if not myDueler then return false end
    local myTeam
    local ok2, t = pcall(function() return myDueler:Get("TeamID") end)
    if ok2 then myTeam = t end
    if myTeam == nil then return false end
    local ok3, theirDuel = pcall(function() return dc:GetDuel(player) end)
    if not ok3 or not theirDuel then return false end
    if theirDuel ~= myDuel then return false end
    local theirDueler = theirDuel:GetDueler(player)
    if not theirDueler then return false end
    local ok4, theirTeam = pcall(function() return theirDueler:Get("TeamID") end)
    if not ok4 or theirTeam == nil then return false end
    return theirTeam ~= myTeam
end

local function IsEnemyNonDuel(player)
    if not player or player == LocalPlayer then return false end
    local myChar = LocalPlayer.Character
    if not myChar then return false end
    local myHum = myChar:FindFirstChildOfClass("Humanoid")
    if not myHum or myHum.Health <= 0 then return false end
    local char = player.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    local myPlayerTeam = LocalPlayer.Team
    local theirPlayerTeam = player.Team
    if myPlayerTeam ~= nil and theirPlayerTeam ~= nil then
        return theirPlayerTeam ~= myPlayerTeam
    end
    return true
end

local function IsEnemy(player)
    if TargetMode == "duel" then
        return IsEnemyDuel(player)
    else
        return IsEnemyNonDuel(player)
    end
end

local function GetFighter(player)
    local fc = GetFighterController()
    if not fc then return nil end
    local ok, f = pcall(function() return fc:GetFighter(player) end)
    if ok then return f end
    return nil
end
local function GetHead(player)
    local char = player.Character
    if not char then return nil end
    return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end
local function GetRoot(player)
    local char = player.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
end
local function GetHumanoid(player)
    local char = player.Character
    if not char then return nil end
    return char:FindFirstChildOfClass("Humanoid")
end
local function IsLocalAlive()
    local char = LocalPlayer.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    return hum.Health > 0
end
local function FindClosestEnemy()
    local myChar = LocalPlayer.Character
    if not myChar then return nil end
    local myRoot = myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return nil end
    local closest, dist = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if not IsEnemy(p) then continue end
        local hum = GetHumanoid(p)
        if not hum or hum.Health <= 0 then continue end
        local head = GetHead(p)
        if not head then continue end
        local d = (head.Position - myRoot.Position).Magnitude
        if d < dist then dist, closest = d, p end
    end
    return closest
end

local function HasForcefield(player)
    local char = player.Character
    if not char then return false end
    if char:FindFirstChildOfClass("ForceField") then return true end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum:FindFirstChildOfClass("ForceField") then return true end
    local root = char:FindFirstChild("HumanoidRootPart")
    if root then
        for _, c in ipairs(root:GetChildren()) do
            local n = c.Name:lower()
            if n:find("invinc") or n:find("shield") then return true end
        end
    end
    local fighter = GetFighter(player)
    if fighter then
        local entity = fighter.Entity
        if entity then
            local ok, inv = pcall(function() return entity:Get("IsInvincible") end)
            if ok and inv == true then return true end
        end
        local ok2, inv2 = pcall(function() return fighter:Get("IsInvincible") end)
        if ok2 and inv2 == true then return true end
    end
    return false
end

local function StartLoopTP(getHeadFn)
    AtSavedPosition = false
    if LoopTPConnection then LoopTPConnection:Disconnect() end
    LoopTPConnection = RunService.Heartbeat:Connect(function()
        if not RagebotEnabled then
            if LoopTPConnection then LoopTPConnection:Disconnect(); LoopTPConnection = nil end
            return
        end
        if VoidLoopActive or VoidReturning then return end
        if not IsLocalAlive() then return end
        local char = LocalPlayer.Character
        if not char then return end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then return end
        local head = getHeadFn()
        if not head or not head.Parent then return end
        root.CFrame   = CFrame.new(head.Position + Vector3.new(0, CONFIG.LoopTPHeight, 0))
        root.Velocity = Vector3.zero
    end)
end
local function StopLoopTP()
    if LoopTPConnection then LoopTPConnection:Disconnect(); LoopTPConnection = nil end
end
local function TeleportToSaved()
    if not SavedCFrame then
        AtSavedPosition = true
        return
    end
    local char = LocalPlayer.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if root then
        root.CFrame = SavedCFrame
        root.Velocity = Vector3.zero
        AtSavedPosition = true
    end
end

local function GetEquippedGun()
    local fighter = GetFighter(LocalPlayer)
    if not fighter then return nil end
    local item = fighter.EquippedItem
    if item and item.StartShooting then return item end
    return nil
end
local function GetWeaponName(gun)
    if not gun then return "", false end
    local candidates = { gun.Name, gun._name }
    local ok, infoName = pcall(function() return gun.Info and gun.Info.Name end)
    if ok and type(infoName) == "string" then table.insert(candidates, infoName) end
    local ok2, getVal = pcall(function() return gun:Get("Name") end)
    if ok2 and type(getVal) == "string" then table.insert(candidates, getVal) end
    for _, c in ipairs(candidates) do
        if type(c) == "string" and #c > 0 then
            local low = c:lower()
            for _, wname in ipairs(CONFIG.AimbotWeapons) do
                if low:find(wname, 1, true) then return c, true end
            end
        end
    end
    return candidates[1] or "", false
end
local function IsAimbotWeapon(gun)
    local _, isAim = GetWeaponName(gun)
    return isAim
end
local function IsKnife(gun)
    if not gun then return false end
    local candidates = { gun.Name, gun._name }
    local ok, infoName = pcall(function() return gun.Info and gun.Info.Name end)
    if ok and type(infoName) == "string" then table.insert(candidates, infoName) end
    local ok2, getVal = pcall(function() return gun:Get("Name") end)
    if ok2 and type(getVal) == "string" then table.insert(candidates, getVal) end
    for _, c in ipairs(candidates) do
        if type(c) == "string" and c:lower():find("knife", 1, true) then
            return true
        end
    end
    return false
end

local function IsReloading(gun)
    if not gun then return false end
    local ammo = gun:Get("Ammo")
    return type(ammo) == "number" and ammo <= 0
end

local function ApplyCooldownScale(gun)
    local scale = GetCooldownScale()
    local info  = gun.Info
    local now   = tick()
    local ammo  = gun:Get("Ammo")
    local has_ammo = (ammo == nil) or (type(ammo) == "number" and ammo > 0)

    if has_ammo then
        gun._reload_cooldown          = 0
        gun._reload_cancel_cooldown   = 0
        gun._reload_cancel_expiration = 0
        gun._reload_delay             = 0
    end

    if info and info.ShootCooldown then
        local cap = now + info.ShootCooldown * scale
        if gun._shoot_cooldown and gun._shoot_cooldown > cap then
            gun._shoot_cooldown = cap
        end
    else
        gun._shoot_cooldown = 0
    end

    gun._shoot_cooldown_no_ammo      = 0
    gun._last_shot                   = 0
    gun._is_revolver_quick_shooting  = nil
    gun._is_input_queueing           = false
    gun._shot_but_ammo_hasnt_updated = false

    if Power >= 350 then
        gun._equip_finish  = 0
        gun._pending_equip = 0
    end

    if gun._attack_cooldown ~= nil then
        gun._attack_cooldown = 0
    end
end

local function CancelVoidTween()
    if VoidTween then
        pcall(function() VoidTween:Cancel() end)
        VoidTween = nil
    end
end

local function StopVoidTween()
    VoidLoopActive = false
    CancelVoidTween()
end

local function TweenBackToSaved(onDone)
    if not SavedCFrame then
        VoidReturning = false
        if onDone then onDone() end
        return
    end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        VoidReturning = false
        if onDone then onDone() end
        return
    end

    VoidReturning = true
    CancelVoidTween()

    local tw = TweenService:Create(
        root,
        TweenInfo.new(CONFIG.VoidReturnTime, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0),
        { CFrame = SavedCFrame }
    )
    VoidTween = tw
    tw:Play()
    tw.Completed:Connect(function(state)
        if VoidTween == tw then VoidTween = nil end
        if state == Enum.PlaybackState.Completed and root and root.Parent then
            root.Velocity = Vector3.zero
        end
        VoidReturning = false
        if onDone then onDone() end
    end)
end

function RequestReturnToSaved(reason)
    if PendingReturn then return end
    if AtSavedPosition then return end

    if VoidSpamEnabled and (VoidLoopActive or VoidTween ~= nil) then
        PendingReturn = true
        StopVoidTween()
        TweenBackToSaved(function()
            PendingReturn = false
            AtSavedPosition = true
        end)
    else
        StopVoidTween()
        TeleportToSaved()
        AtSavedPosition = true
    end
end

local function SyncSavedPositionIfIdle()
    if not RagebotEnabled then return end
    if IsShooting then return end
    if not AtSavedPosition then return end
    if PendingReturn then return end
    if VoidLoopActive or VoidTween then return end
    if not IsLocalAlive() then return end

    local char = LocalPlayer.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    SavedCFrame = root.CFrame
end

local function ReturnToSavedIfNotShooting()
    if IsShooting then return end
    if not RagebotEnabled then return end
    StopLoopTP()
    RequestReturnToSaved("idle")
end

local function StartVoidTween()
    if VoidLoopActive then return end
    if VoidReturning then return end
    if not RagebotEnabled or not VoidSpamEnabled then return end
    if not IsLocalAlive() then return end

    local char = LocalPlayer.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    StopLoopTP()
    AtSavedPosition = false
    VoidLoopActive = true

    local function runTween()
        if not VoidLoopActive then return end
        if not RagebotEnabled or not VoidSpamEnabled then
            VoidLoopActive = false
            return
        end
        if not IsLocalAlive() then VoidLoopActive = false; return end

        local c = LocalPlayer.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if not r then VoidLoopActive = false; return end

        local target = CFrame.new(CONFIG.VoidCoord, CONFIG.VoidCoord, CONFIG.VoidCoord)
        local tw = TweenService:Create(
            r,
            TweenInfo.new(CONFIG.VoidTweenTime, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0),
            { CFrame = target }
        )
        VoidTween = tw
        tw:Play()
        tw.Completed:Connect(function(state)
            if VoidTween == tw then VoidTween = nil end
            if state == Enum.PlaybackState.Completed and VoidLoopActive then
                task.defer(runTween)
            end
        end)
    end

    runTween()
end

local function GetSilentAimHead()
    local t = SilentAimTarget
    if not t then return nil end
    local char = t.Character
    if not char then return nil end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    if not head then return nil end
    return head
end

local function SnapCameraToSilentAim()
    local head = GetSilentAimHead()
    if not head then return false end
    local origin = Camera.CFrame.Position
    local aimPos = head.Position + CONFIG.AimPointOffset
    if (aimPos - origin).Magnitude < 0.001 then return false end
    Camera.CFrame = CFrame.lookAt(origin, aimPos)
    return true
end

local function SilentAimRenderStep()
    if not SilentAimActive then return end
    if not IsLocalAlive() then return end
    local head = GetSilentAimHead()
    if not head then return end
    if IsReloading(GetEquippedGun()) then return end

    if HoldFramesLeft > 0 then
        HoldFramesLeft = HoldFramesLeft - 1
    end

    SnapCameraToSilentAim()
end

local function StartSilentAim(target)
    SilentAimTarget = target
    SilentAimActive = true
    HoldFramesLeft  = 0
    pcall(function()
        RunService:UnbindFromRenderStep(SilentAimBindName)
    end)
    RunService:BindToRenderStep(
        SilentAimBindName,
        CONFIG.SilentAimPriority,
        SilentAimRenderStep
    )
end

local function StopSilentAim()
    SilentAimActive = false
    SilentAimTarget = nil
    HoldFramesLeft  = 0
    pcall(function()
        RunService:UnbindFromRenderStep(SilentAimBindName)
    end)
end

local function FireShotsSilent(head, count)
    local gun = GetEquippedGun()
    if not gun then return 0 end
    local fighter = gun.ClientFighter
    if not fighter or not fighter:IsAlive() then return 0 end

    local fired = 0
    for _ = 1, count do
        local liveHead = GetSilentAimHead() or head
        if not liveHead or not liveHead.Parent then break end

        local ammo = gun:Get("Ammo")
        if type(ammo) == "number" and ammo <= 0 then break end

        local origin = Camera.CFrame.Position
        local aimPos = liveHead.Position + CONFIG.AimPointOffset
        if (aimPos - origin).Magnitude > 0.001 then
            Camera.CFrame = CFrame.lookAt(origin, aimPos)
        end

        pcall(ApplyCooldownScale, gun)

        local ok, res = pcall(function()
            return fighter:Input("StartShooting")
        end)

        if ok and res == true then
            fired = fired + 1
            PlayShootSound()
            HoldFramesLeft = CONFIG.HoldAfterShotFrames
            SnapCameraToSilentAim()
        end
    end

    if fired > 0 then PushNotification("HIT") end
    return fired
end

local function TeleportBehindTarget(targetPlayer)
    if not targetPlayer then return end
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end
    local tRoot = GetRoot(targetPlayer)
    if not tRoot then return end

    local behind = tRoot.CFrame.LookVector * -CONFIG.KnifeBackOffset
    local spawnPos = tRoot.Position + behind + Vector3.new(0, CONFIG.KnifeHeightOffset, 0)
    myRoot.CFrame = CFrame.new(spawnPos, tRoot.Position)
    myRoot.Velocity = Vector3.zero
end

local function StabTarget(targetPlayer)
    local gun = GetEquippedGun()
    if not gun then return 0 end
    local fighter = gun.ClientFighter
    if not fighter or not fighter:IsAlive() then return 0 end

    TeleportBehindTarget(targetPlayer)

    local fired = 0
    for _ = 1, 3 do
        pcall(ApplyCooldownScale, gun)
        local ok, res = pcall(function()
            return fighter:Input("StartAiming")
        end)
        if ok and res == true then
            fired = fired + 1
            PlayShootSound()
        end
        RunService.Heartbeat:Wait()
    end

    if fired > 0 then PushNotification("STAB") end
    return fired
end

local function HookAmmoSignal()
    local gun = GetEquippedGun()
    if not gun then return end
    if ammoConn then ammoConn:Disconnect(); ammoConn = nil end

    lastKnownAmmo = gun:Get("Ammo")
    if type(lastKnownAmmo) ~= "number" then lastKnownAmmo = nil end

    ammoConn = gun:GetDataChangedSignal("Ammo"):Connect(function()
        if not RagebotEnabled or not IsShooting then return end
        local g = GetEquippedGun()
        if g ~= gun then return end
        if not IsLocalAlive() then return end

        local ammo = g:Get("Ammo")
        if type(ammo) ~= "number" then return end

        local prev = lastKnownAmmo
        lastKnownAmmo = ammo

        if prev and ammo <= prev then return end
        if ammo <= 0 then return end

        local target = SilentAimTarget or CurrentTarget
        if not target then return end
        local head = GetHead(target)
        if not head or not head.Parent then return end
        local fighter = g.ClientFighter
        if not fighter or not fighter:IsAlive() then return end

        pcall(ApplyCooldownScale, g)

        local burst = GetFrameBurst()
        for _ = 1, burst do
            local liveHead = GetSilentAimHead() or head
            if not liveHead or not liveHead.Parent then break end
            local a = g:Get("Ammo")
            if type(a) == "number" and a <= 0 then break end

            local origin = Camera.CFrame.Position
            local aimPos = liveHead.Position + CONFIG.AimPointOffset
            if (aimPos - origin).Magnitude > 0.001 then
                Camera.CFrame = CFrame.lookAt(origin, aimPos)
            end

            pcall(ApplyCooldownScale, g)
            local ok, res = pcall(function() return fighter:Input("StartShooting") end)
            if ok and res == true then
                PlayShootSound()
                PushNotification("HIT")
                HoldFramesLeft = CONFIG.HoldAfterShotFrames
                SnapCameraToSilentAim()
            end
        end
    end)
end
local function UnhookAmmoSignal()
    if ammoConn then ammoConn:Disconnect(); ammoConn = nil end
    lastKnownAmmo = nil
end

local function WaitForRespawn()
    while RagebotEnabled do
        if IsLocalAlive() then return end
        task.wait(0.25)
    end
end

local function ProcessTarget(targetPlayer)
    if not targetPlayer then return false end
    if not IsLocalAlive() then return false end

    local g0 = GetEquippedGun()
    if g0 ~= lastHookedGun then
        lastHookedGun = g0
        HookAmmoSignal()
    end

    local head = GetHead(targetPlayer)
    if not head then return false end

    local movedBack = false
    while RagebotEnabled and HasForcefield(targetPlayer) do
        if not IsLocalAlive() then return false end
        if not movedBack then
            movedBack = true
            StopLoopTP()
            RequestReturnToSaved("forcefield")
        end
        task.wait(CONFIG.ForcefieldCheckInterval)
        if not targetPlayer.Parent or not targetPlayer.Character then return false end
        head = GetHead(targetPlayer)
        if not head then return false end
    end
    if not RagebotEnabled then return false end

    AtSavedPosition = false
    IsShooting = true
    ScanAndMute(LocalPlayer.Character)
    ScanAndMute(Camera)

    local isKnifeMode = IsKnife(g0)

    if not isKnifeMode then
        StartLoopTP(function() return GetHead(targetPlayer) end)
        StartSilentAim(targetPlayer)
    end

    local wasReloading = false

    local function tickReloadReturn(g)
        if isKnifeMode then return end
        local reloading = IsReloading(g)
        if reloading and not wasReloading then
            wasReloading = true
            StopLoopTP()
            RequestReturnToSaved("reload")
        elseif not reloading and wasReloading then
            wasReloading = false
            StartLoopTP(function() return GetHead(targetPlayer) end)
        end
    end

    while RagebotEnabled and IsShooting do
        if not IsLocalAlive() then break end
        local hum = GetHumanoid(targetPlayer)
        if not hum or hum.Health <= 0 then break end
        if not targetPlayer.Character or not targetPlayer.Character.Parent then break end

        local g = GetEquippedGun()
        if g then pcall(ApplyCooldownScale, g) end
        tickReloadReturn(g)

        if g ~= lastHookedGun then
            lastHookedGun = g
            HookAmmoSignal()
            isKnifeMode = IsKnife(g)
            if isKnifeMode then
                StopLoopTP()
                StopSilentAim()
            else
                StartLoopTP(function() return GetHead(targetPlayer) end)
                StartSilentAim(targetPlayer)
            end
        end

        if HasForcefield(targetPlayer) then
            task.wait(CONFIG.ForcefieldCheckInterval)
            continue
        end

        local h = GetHead(targetPlayer)
        if not h then break end

        if isKnifeMode then
            StabTarget(targetPlayer)
        else
            if not IsReloading(g) then
                if g then
                    local fighter = g.ClientFighter
                    if fighter and fighter:IsAlive() then
                        FireShotsSilent(h, GetFrameBurst())
                    end
                end
            end
        end

        local delay = GetDelay()
        if Power >= 990 then
            task.wait()
        elseif delay <= 0.008 then
            RunService.Heartbeat:Wait()
        else
            task.wait(delay)
        end
    end

    if wasReloading then
        wasReloading = false
        if RagebotEnabled and IsShooting and IsLocalAlive() and not isKnifeMode then
            StartLoopTP(function() return GetHead(targetPlayer) end)
        end
    end

    StopSilentAim()
    IsShooting = false
    StopLoopTP()
    return true
end

local function RagebotLoop()
    local lastRecheck = 0
    local cachedTarget = nil
    while RagebotEnabled do
        if not IsLocalAlive() then
            IsShooting = false
            StopLoopTP()
            StopSilentAim()
            UnhookAmmoSignal()
            lastHookedGun = nil
            WaitForRespawn()
            if RagebotEnabled then
                local char = LocalPlayer.Character
                if char then
                    local root = char:FindFirstChild("HumanoidRootPart")
                    if root then
                        SavedCFrame = root.CFrame
                        AtSavedPosition = true
                    end
                end
                HookAmmoSignal()
            end
            continue
        end

        local now = tick()
        if now - lastRecheck >= CONFIG.TargetRecheckInterval or not cachedTarget then
            lastRecheck = now
            cachedTarget = FindClosestEnemy()
        end

        if CurrentTarget and CurrentTarget ~= cachedTarget then
            local prevHum = GetHumanoid(CurrentTarget)
            if prevHum and prevHum.Health <= 0 and lastKillPlayedFor ~= CurrentTarget then
                lastKillPlayedFor = CurrentTarget
                PlayKillSound()
            end
        end

        local validTarget = false
        if cachedTarget then
            local hum = GetHumanoid(cachedTarget)
            if hum and hum.Health > 0
                and cachedTarget.Character
                and cachedTarget.Character.Parent then
                validTarget = true
            end
        end

        if validTarget then
            CurrentTarget = cachedTarget
            if not IsShooting then
                local char = LocalPlayer.Character
                if char then
                    local root = char:FindFirstChild("HumanoidRootPart")
                    if root then
                        SavedCFrame = root.CFrame
                        AtSavedPosition = true
                    end
                end
            end
            ProcessTarget(cachedTarget)

            local postHum = GetHumanoid(cachedTarget)
            if postHum and postHum.Health <= 0 and lastKillPlayedFor ~= cachedTarget then
                lastKillPlayedFor = cachedTarget
                PlayKillSound()
            end
        else
            CurrentTarget = nil
            IsShooting    = false
            StopSilentAim()
            StopLoopTP()
            RequestReturnToSaved("no-target")
            task.wait(0.25)
        end

        SyncSavedPositionIfIdle()
    end

    StopVoidTween()
end

local function ToggleRagebot()
    RagebotEnabled = not RagebotEnabled
    if RagebotEnabled then
        local char = LocalPlayer.Character
        if char then
            local root = char:FindFirstChild("HumanoidRootPart")
            if root then SavedCFrame = root.CFrame end
            HookGunSoundMute(char)
        end
        AtSavedPosition = true
        PendingReturn = false
        lastKillPlayedFor = nil
        HookAmmoSignal()
        task.spawn(RagebotLoop)
        PushNotification("RAGEBOT: ON")
    else
        IsShooting = false
        StopLoopTP()
        StopSilentAim()
        AtSavedPosition = false
        PendingReturn = false
        RequestReturnToSaved("toggle-off")
        UnhookAmmoSignal()
        ClearNotifications()
        lastHookedGun = nil
        PushNotification("RAGEBOT: OFF")
    end
end

local function ToggleMode()
    if TargetMode == "duel" then
        TargetMode = "nonduel"
    else
        TargetMode = "duel"
    end
    PushNotification("MODE: " .. (TargetMode == "duel" and "DUEL" or "NON DUEL"))
    CurrentTarget = nil
    if RagebotEnabled then
        StopSilentAim()
    end
end

local function ToggleVoidSpam()
    VoidSpamEnabled = not VoidSpamEnabled
    PushNotification("VOID SPAM: " .. (VoidSpamEnabled and "ON" or "OFF"))

    if not VoidSpamEnabled then
        StopLoopTP()
        AtSavedPosition = false
        RequestReturnToSaved("void-off")
    else
        if RagebotEnabled and not IsShooting then
            AtSavedPosition = false
            StartVoidTween()
        end
    end
end

local function ApplyWalkSpeed()
    if not WalkSpeedEnabled then return end
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local moveVec = hum.MoveDirection
    if moveVec.Magnitude < 0.05 then
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0)
        return
    end
    local dir = moveVec.Unit
    local v = root.AssemblyLinearVelocity
    root.AssemblyLinearVelocity = Vector3.new(
        dir.X * WalkSpeedValue,
        v.Y,
        dir.Z * WalkSpeedValue
    )
end

local function ApplyNoclip()
    if not NoclipEnabled then return end
    local char = LocalPlayer.Character
    if not char then return end
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            if d.CanCollide then d.CanCollide = false end
        end
    end
end

local function StartCharLoop()
    if CharLoopConnection then CharLoopConnection:Disconnect() end
    CharLoopConnection = RunService.Heartbeat:Connect(function()
        if WalkSpeedEnabled then ApplyWalkSpeed() end
        if NoclipEnabled then ApplyNoclip() end
    end)
end

local function StartJumpRequest()
    if JumpRequestConn then JumpRequestConn:Disconnect() end
    JumpRequestConn = UserInputService.JumpRequest:Connect(function()
        if not InfJumpEnabled then return end
        local char = LocalPlayer.Character
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        if hum.Health <= 0 then return end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then return end
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(v.X, JumpPowerValue, v.Z)
    end)
end

StartCharLoop()
StartJumpRequest()

local Sections = { "Rage", "Combat", "Character", "Visuals", "Discord", "Me", "Config" }
local sectionButtons = {}
local activeSection = nil
local meTabConnection = nil
local meLabels = {}
local sectionGeneration = 0

local function clearMeConnection()
    if meTabConnection then
        meTabConnection:Disconnect()
        meTabConnection = nil
    end
    meLabels = {}
end

local function makeControlRow(parent, order)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 30)
    row.BackgroundTransparency = 1
    row.LayoutOrder = order
    row.Parent = parent
    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.Padding = UDim.new(0, 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Parent = row
    return row
end

local function makeToggleButton(parent, order, getText, onClick)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 200, 0, 26)
    btn.BackgroundColor3 = COLORS.Accent
    btn.Text = getText()
    btn.TextColor3 = COLORS.Text
    btn.Font = FONT
    btn.TextSize = 13
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    btn.LayoutOrder = order
    btn.Parent = parent
    addCorner(btn, 5)
    local stroke = addStroke(btn, COLORS.Stroke, 1)
    btn.MouseEnter:Connect(function()
        btn.BackgroundColor3 = COLORS.AccentHover
        stroke.Color = COLORS.StrokeActive
    end)
    btn.MouseLeave:Connect(function()
        btn.BackgroundColor3 = COLORS.Accent
        stroke.Color = COLORS.Stroke
    end)
    btn.MouseButton1Click:Connect(function()
        onClick()
        btn.Text = getText()
    end)
    return btn
end

local function makeTextBox(parent, order, placeholder, getValue, onCommit)
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(0, 110, 0, 26)
    box.BackgroundColor3 = COLORS.PanelDark
    box.Text = tostring(getValue())
    box.PlaceholderText = placeholder
    box.TextColor3 = COLORS.Text
    box.PlaceholderColor3 = COLORS.TextDim
    box.Font = FONT
    box.TextSize = 13
    box.BorderSizePixel = 0
    box.ClearTextOnFocus = false
    box.LayoutOrder = order
    box.Parent = parent
    addCorner(box, 5)
    addStroke(box, COLORS.Stroke, 1)
    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then
            onCommit(n)
        else
            box.Text = tostring(getValue())
        end
    end)
    return box
end

local function buildMeTab(myGen)
    if myGen ~= sectionGeneration then return end
    local gameName = "Unknown"
    pcall(function()
        local ok, info = pcall(function()
            return MarketplaceService:GetProductInfo(game.PlaceId)
        end)
        if ok and info and info.Name then
            gameName = info.Name
        end
    end)
    if myGen ~= sectionGeneration then return end
    local fpsValue = 0
    local lastFpsUpdate = 0
    local frames = 0
    local order = 1
    local function addRow(label, getValue)
        if myGen ~= sectionGeneration then return end
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -8, 0, 24)
        row.Position = UDim2.new(0, 0, 0, 0)
        row.BackgroundTransparency = 1
        row.LayoutOrder = order
        order = order + 1
        row.Parent = ContentBody
        local keyLbl = Instance.new("TextLabel")
        keyLbl.Size = UDim2.new(0, 140, 1, 0)
        keyLbl.BackgroundTransparency = 1
        keyLbl.Text = label
        keyLbl.TextColor3 = COLORS.TextDim
        keyLbl.Font = FONT
        keyLbl.TextSize = 13
        keyLbl.TextXAlignment = Enum.TextXAlignment.Left
        keyLbl.TextTruncate = Enum.TextTruncate.AtEnd
        keyLbl.Parent = row
        local valLbl = Instance.new("TextLabel")
        valLbl.Size = UDim2.new(1, -150, 1, 0)
        valLbl.Position = UDim2.new(0, 150, 0, 0)
        valLbl.BackgroundTransparency = 1
        valLbl.Text = tostring(getValue() or "N/A")
        valLbl.TextColor3 = COLORS.Text
        valLbl.Font = FONT
        valLbl.TextSize = 13
        valLbl.TextXAlignment = Enum.TextXAlignment.Left
        valLbl.TextTruncate = Enum.TextTruncate.AtEnd
        valLbl.Parent = row
        table.insert(meLabels, { label = valLbl, getter = getValue })
    end
    addRow("Game:", function() return gameName end)
    addRow("Username:", function() return LocalPlayer.Name end)
    addRow("Display Name:", function() return LocalPlayer.DisplayName end)
    addRow("User ID:", function() return tostring(LocalPlayer.UserId) end)
    addRow("Account Age:", function() return tostring(LocalPlayer.AccountAge) .. " days" end)
    addRow("Place ID:", function() return tostring(game.PlaceId) end)
    addRow("Server ID:", function() return game.JobId ~= "" and game.JobId or "Private" end)
    addRow("Platform:", function() return UserInputService.TouchEnabled and "Mobile" or "PC" end)
    addRow("Ping:", function()
        local ok, ping = pcall(function()
            return Stats.Network.ServerStatsItem["Data Ping"]:GetValueString()
        end)
        if ok and ping then return ping end
        return "N/A"
    end)
    addRow("FPS:", function() return tostring(math.floor(fpsValue + 0.5)) end)
    if myGen ~= sectionGeneration then return end
    meTabConnection = RunService.RenderStepped:Connect(function(dt)
        if myGen ~= sectionGeneration then
            clearMeConnection()
            return
        end
        if not ContentBody or not ContentBody.Parent then return end
        frames = frames + 1
        lastFpsUpdate = lastFpsUpdate + dt
        if lastFpsUpdate >= 0.25 then
            fpsValue = frames / lastFpsUpdate
            frames = 0
            lastFpsUpdate = 0
        end
        for _, entry in ipairs(meLabels) do
            if entry.label and entry.label.Parent then
                local ok, v = pcall(entry.getter)
                if ok then
                    entry.label.Text = tostring(v or "N/A")
                end
            end
        end
    end)
end

local function buildRageTab(myGen)
    if myGen ~= sectionGeneration then return end
    local order = 1
    local function addButton(label, getText, onClick)
        if myGen ~= sectionGeneration then return end
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -8, 0, 28)
        btn.Position = UDim2.new(0, 0, 0, 0)
        btn.BackgroundColor3 = COLORS.Accent
        btn.Text = getText()
        btn.TextColor3 = COLORS.Text
        btn.Font = FONT
        btn.TextSize = 14
        btn.AutoButtonColor = false
        btn.BorderSizePixel = 0
        btn.LayoutOrder = order
        order = order + 1
        btn.Parent = ContentBody
        addCorner(btn, 5)
        local stroke = addStroke(btn, COLORS.Stroke, 1)
        btn.MouseEnter:Connect(function()
            btn.BackgroundColor3 = COLORS.AccentHover
            stroke.Color = COLORS.StrokeActive
        end)
        btn.MouseLeave:Connect(function()
            btn.BackgroundColor3 = COLORS.Accent
            stroke.Color = COLORS.Stroke
        end)
        btn.MouseButton1Click:Connect(function()
            onClick()
            btn.Text = getText()
        end)
        return btn
    end
    addButton(
        "Ragebot",
        function() return "RAGEBOT: " .. (RagebotEnabled and "ON" or "OFF") end,
        function() ToggleRagebot() end
    )
    addButton(
        "Mode",
        function() return "MODE: " .. (TargetMode == "duel" and "DUEL" or "NON DUEL") end,
        function() ToggleMode() end
    )
    addButton(
        "VoidSpam",
        function() return "VOID SPAM: " .. (VoidSpamEnabled and "ON" or "OFF") end,
        function() ToggleVoidSpam() end
    )
end

local function buildCharacterTab(myGen)
    if myGen ~= sectionGeneration then return end
    local order = 1
    local wsRow = makeControlRow(ContentBody, order); order = order + 1
    local wsBtn = makeToggleButton(wsRow, 1,
        function() return "WALKSPEED: " .. (WalkSpeedEnabled and "ON" or "OFF") end,
        function()
            WalkSpeedEnabled = not WalkSpeedEnabled
            PushNotification("WALKSPEED: " .. (WalkSpeedEnabled and "ON" or "OFF"))
        end
    )
    local wsBox = makeTextBox(wsRow, 2, "speed", function() return WalkSpeedValue end,
        function(n)
            WalkSpeedValue = n
            PushNotification("WS = " .. tostring(n))
        end
    )
    local ijRow = makeControlRow(ContentBody, order); order = order + 1
    local ijBtn = makeToggleButton(ijRow, 1,
        function() return "INF JUMP: " .. (InfJumpEnabled and "ON" or "OFF") end,
        function()
            InfJumpEnabled = not InfJumpEnabled
            PushNotification("INF JUMP: " .. (InfJumpEnabled and "ON" or "OFF"))
        end
    )
    local ijBox = makeTextBox(ijRow, 2, "power", function() return JumpPowerValue end,
        function(n)
            JumpPowerValue = n
            PushNotification("JP = " .. tostring(n))
        end
    )
    local ncBtn = makeToggleButton(ContentBody, order,
        function() return "NOCLIP: " .. (NoclipEnabled and "ON" or "OFF") end,
        function()
            NoclipEnabled = not NoclipEnabled
            PushNotification("NOCLIP: " .. (NoclipEnabled and "ON" or "OFF"))
            if not NoclipEnabled then
                local char = LocalPlayer.Character
                if char then
                    for _, d in ipairs(char:GetDescendants()) do
                        if d:IsA("BasePart") then d.CanCollide = true end
                    end
                end
            end
        end
    )
    ncBtn.Size = UDim2.new(1, -8, 0, 26)
    ncBtn.LayoutOrder = order
end

local function setActiveSection(name)
    sectionGeneration = sectionGeneration + 1
    local myGen = sectionGeneration
    activeSection = name
    for sName, data in pairs(sectionButtons) do
        if sName == name then
            data.stroke.Color = COLORS.StrokeActive
            data.btn.TextColor3 = COLORS.Text
        else
            data.stroke.Color = COLORS.Stroke
            data.btn.TextColor3 = COLORS.TextDim
        end
    end
    ContentTitle.Text = name
    clearMeConnection()
    for _, c in ipairs(ContentBody:GetChildren()) do
        if c:IsA("GuiObject") then c:Destroy() end
    end
    if name == "Rage" then
        buildRageTab(myGen)
    elseif name == "Character" then
        buildCharacterTab(myGen)
    elseif name == "Me" then
        buildMeTab(myGen)
    end
end

for i, name in ipairs(Sections) do
    local btn = Instance.new("TextButton")
    btn.Name = name .. "Btn"
    btn.Size = UDim2.new(0, 74, 0, 26)
    btn.BackgroundColor3 = COLORS.Panel
    btn.Text = name
    btn.TextColor3 = COLORS.TextDim
    btn.Font = FONT
    btn.TextSize = 12
    btn.AutoButtonColor = false
    btn.LayoutOrder = i
    btn.Parent = SectionBar
    addCorner(btn, 5)
    local stroke = addStroke(btn, COLORS.Stroke, 1)
    btn.MouseEnter:Connect(function()
        if activeSection ~= name then
            btn.BackgroundColor3 = COLORS.AccentHover
            stroke.Color = COLORS.StrokeActive
        end
    end)
    btn.MouseLeave:Connect(function()
        if activeSection ~= name then
            btn.BackgroundColor3 = COLORS.Panel
            stroke.Color = COLORS.Stroke
        end
    end)
    btn.MouseButton1Click:Connect(function()
        setActiveSection(name)
    end)
    sectionButtons[name] = { btn = btn, stroke = stroke }
end

setActiveSection("Rage")

local isOpen = true
local isLocked = false

local function updateLockVisual()
    if isLocked then
        LockBtn.Text = "LOCKED"
        LockBtn.TextColor3 = Color3.fromRGB(255, 90, 90)
    else
        LockBtn.Text = "UNLOCKED"
        LockBtn.TextColor3 = COLORS.Text
    end
end

ToggleBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    MainFrame.Visible = isOpen
end)

LockBtn.MouseButton1Click:Connect(function()
    isLocked = not isLocked
    setMainLocked(isLocked)
    updateLockVisual()
end)

updateLockVisual()
makeDraggable(ToggleBtn, ToggleBtn)
makeDraggable(LockBtn, LockBtn)

UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == CONFIG.ToggleKey then ToggleRagebot() end
end)

LocalPlayer.CharacterAdded:Connect(function(char)
    HookGunSoundMute(char)
    task.wait(1)
    if RagebotEnabled then
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if root then
            SavedCFrame = root.CFrame
            AtSavedPosition = true
        end
        lastHookedGun = nil
        HookAmmoSignal()
    end
end)

if LocalPlayer.Character then
    HookGunSoundMute(LocalPlayer.Character)
end

print("[Rudraware] Velocity-based WS/InfJump. Toggle: RightShift.")
