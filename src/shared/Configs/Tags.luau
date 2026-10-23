local Tags = {}

Tags.SellAnimalsPrompt = "SellAnimalsPrompt"
Tags.SellAnimalsHitbox = "SellAnimalsHitbox"
Tags.BridgePart = "BridgePart" -- the walkable hitbox (PrimaryPart) of every generated bridge tile
Tags.GenerateBridgeParts = "GenerateBridgeParts" -- flat marker over a gap; BridgeGenerationController tiles its top face
Tags.BridgeFallZone = "BridgeFallZone" -- volume filling a gap; BridgeFallService sends anyone inside it back to its ReturnPoint
Tags.Tree = "Tree" -- stamped on every client-side tree clone (TreeController); TreeTargeting finds trees by it

Tags.Floaty = "Floaty"
Tags.Shiny = "Shiny"
Tags.RayBackground = "RayBackground"
Tags.Wiggle = "Wiggle"
Tags.IconRain = "IconRain"

return Tags