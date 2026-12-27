local SHOULD_RAGDOLL_TAG = "KF_Should_Ragdoll"

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RigTypes = require(script.RigTypes)

local SKELETON_FOLDER_NAME = "KF_RAGDOLL_SKELETON"
local BODY_PARTS = { "Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }

local function CloneBodyPart(part: BasePart): BasePart
	local newPart = Instance.fromExisting(part)
	newPart.Transparency = 1

	newPart.CollisionGroup = "Ragdoll"
	newPart.CanCollide = true
	newPart.CanTouch = false
	newPart.CanQuery = false

	-- some ragdoll constraints use the default attachments
	for _, child in part:GetChildren() do
		if child:IsA("Attachment") then
			child:Clone().Parent = newPart
		end
	end
	return newPart
end

-- Activating ragdoll on an arbitrary model with a Humanoid:
local function EnableRagdoll(model: Model)
	local hrp = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local realTorso = model:FindFirstChild("Torso")
	local isSelfRagdoll = RunService:IsClient() and model == Players.LocalPlayer.Character

	if not humanoid or not realTorso or not hrp or not hrp:IsA("BasePart") then
		return
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	local rootAttachment = hrp:FindFirstChild("RootAttachment") :: Attachment?
	local rootJoint = hrp:FindFirstChild("RootJoint")

	if not rootAttachment or not animator or not rootJoint or not rootJoint:IsA("Motor6D") then
		return
	end

	rootJoint.Enabled = false
	hrp.CanCollide = true
	hrp.CollisionGroup = "Combatants2"

	local savedTracks = {}

	for _, track in animator:GetPlayingAnimationTracks() do
		if not track.Looped then
			track:Stop()
		end
	end

	local animatorConnection = animator.AnimationPlayed:Connect(function(track)
		table.insert(savedTracks, {
			track = track,
			savedTime = time() - track.TimePosition,
		})
		track:Stop()
	end)

	for _, motor in realTorso:GetChildren() do
		if motor:IsA("Motor6D") then
			motor.Enabled = false
		end
	end

	local skeletonFolder = Instance.new("Folder")
	skeletonFolder.Name = SKELETON_FOLDER_NAME

	if isSelfRagdoll then
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			workspace.CurrentCamera.CameraSubject = head
		end

		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end

	local alignPosition = Instance.new("AlignPosition")
	alignPosition.Enabled = true
	alignPosition.Attachment1 = rootAttachment
	alignPosition.MaxAxesForce = Vector3.new(9, 9, 9)
	alignPosition.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	alignPosition.Responsiveness = 100
	alignPosition.ApplyAtCenterOfMass = true
	alignPosition.Parent = skeletonFolder

	local partMap = {}

	for _, partName in BODY_PARTS do
		local realPart = model:FindFirstChild(partName)
		if not realPart or not realPart:IsA("BasePart") then
			continue
		end

		local skeletonPart = CloneBodyPart(realPart)
		partMap[skeletonPart] = realPart

		if partName == "Torso" then
			local attachment = Instance.new("Attachment", skeletonPart)
			alignPosition.Attachment0 = attachment
		end

		skeletonPart.Parent = skeletonFolder
	end

	-- Instantiate BallSocketConstraints:
	local attachments = RigTypes.GetAttachments(skeletonFolder, model:GetScale())
	for skeletonPart, realPart in partMap do
		local data = attachments[realPart.Name]
		if not data then
			continue
		end

		local constraint = Instance.new("BallSocketConstraint")
		constraint.Name = "RagdollBallSocketConstraint"
		constraint.Attachment0 = data.a0
		constraint.Attachment1 = data.a1
		constraint.LimitsEnabled = true
		constraint.UpperAngle = data.limits.UpperAngle
		constraint.TwistLimitsEnabled = true
		constraint.TwistLowerAngle = data.limits.TwistLowerAngle
		constraint.TwistUpperAngle = data.limits.TwistUpperAngle
		constraint.Parent = skeletonPart
	end

	-- Instantiate NoCollisionConstraints:
	local parts = RigTypes.GetNoCollisions(skeletonFolder)
	for _, objects in pairs(parts) do
		local constraint = Instance.new("NoCollisionConstraint")
		constraint.Name = "RagdollNoCollisionConstraint"
		constraint.Part0 = objects.part1
		constraint.Part1 = objects.part2
		constraint.Parent = objects.part1
	end

	-- basically the issue here is that the victim's ragdoll may stand up instead of collapsing to the ground
	--	this means that your local ragdoll will follow the elevated HRP position, and float, dangling in mid-air
	--	the idea here is to pull the ragdoll to the ground below the HRP
	--	however we still need the falling effect rather than instantly teleporting to ground level, which is why we wait for movement before pulling downwards
	local lastHrpPosition = hrp.Position
	local hasMoved = false
	local moveConnection = RunService.Heartbeat:Connect(function(dt)
		for skeletonPart, realPart in partMap do
			realPart.CFrame = skeletonPart.CFrame
		end

		alignPosition.MaxAxesForce = Vector3.new(90000, 90000, 90000)
		alignPosition.Mode = Enum.PositionAlignmentMode.TwoAttachment

		if not hasMoved and (hrp.Position - lastHrpPosition).Magnitude < 0.5 then
			return
		end
		hasMoved = true

		local speed = (hrp.Position - lastHrpPosition).Magnitude / dt
		local slowEnough = speed < 5
		lastHrpPosition = hrp.Position

		if slowEnough then
			local castParams = RaycastParams.new()
			castParams.RespectCanCollide = true
			castParams.CollisionGroup = "Debris" -- only collide with the world

			local groundCast = workspace:Raycast(rootAttachment.WorldPosition, Vector3.new(0, -5, 0), castParams)

			if groundCast then
				alignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
				alignPosition.Position = groundCast.Position + Vector3.new(0, 0.5, 0)
				alignPosition.MaxAxesForce = Vector3.new(90000, 0, 90000)

				return
			end
		end
	end)

	skeletonFolder.Destroying:Once(function()
		moveConnection:Disconnect()
		for _, track in savedTracks do
			local currentTrackTime = time() - track.savedTime
			if currentTrackTime < track.track.Length then
				track.track:Play()
				track.track.TimePosition = currentTrackTime
			end
		end
		animatorConnection:Disconnect()
	end)

	skeletonFolder.Parent = model
end

local function DisableRagdoll(model: Model)
	local hrp = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local torso = model:FindFirstChild("Torso")
	local skeletonFolder = model:FindFirstChild(SKELETON_FOLDER_NAME)
	local isSelfRagdoll = RunService:IsClient() and model == Players.LocalPlayer.Character

	if not humanoid or not torso or not skeletonFolder or not hrp or not hrp:IsA("BasePart") then
		return
	end

	skeletonFolder:Destroy()

	local rootJoint = hrp:FindFirstChild("RootJoint")
	if rootJoint and rootJoint:IsA("Motor6D") then
		rootJoint.Enabled = true
	end
	hrp.CanCollide = false

	if isSelfRagdoll then
		workspace.CurrentCamera.CameraSubject = humanoid
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end

	for _, motor in torso:GetChildren() do
		if motor:IsA("Motor6D") then
			motor.Enabled = true
		end
	end
end

local function IsRagdolled(instance: Instance)
	return instance:HasTag(SHOULD_RAGDOLL_TAG)
end

local function SetRagdollEnabled(model: Model)
	model:AddTag(SHOULD_RAGDOLL_TAG)

	-- will primarily be for NPCs. clients will control their own humanoid state
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
end

local function SetRagdollDisabled(model: Model)
	model:RemoveTag(SHOULD_RAGDOLL_TAG)

	-- will primarily be for NPCs. clients will control their own humanoid state
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

if RunService:IsClient() then
	CollectionService:GetInstanceAddedSignal(SHOULD_RAGDOLL_TAG):Connect(function(model)
		if model:IsA("Model") then
			EnableRagdoll(model)
		end
	end)
	CollectionService:GetInstanceRemovedSignal(SHOULD_RAGDOLL_TAG):Connect(function(model)
		if model:IsA("Model") then
			DisableRagdoll(model)
		end
	end)
end

return {
	EnableRagdoll = EnableRagdoll,
	DisableRagdoll = DisableRagdoll,
	IsRagdolled = IsRagdolled,

	SetRagdollEnabled = SetRagdollEnabled,
	SetRagdollDisabled = SetRagdollDisabled,
}