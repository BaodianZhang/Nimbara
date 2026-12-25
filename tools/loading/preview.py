"""Loading-screen preview: cuts the screen-building part out of src/first/Loading.client.luau and wraps it so it
can run in Studio's Edit view (execute_luau). The screen is parented to StarterGui as _LoadPreview, animated for a
moment, then frozen for a screen capture. Usage: python preview.py <theme> <out.luau> [progress 0-1]"""
import sys, re
theme = sys.argv[1]
out = sys.argv[2]
prog = float(sys.argv[3]) if len(sys.argv) > 3 else 0.62
src = open('src/first/Loading.client.luau', encoding='utf-8').read()
a = src.index('local TIPS = {')
b = src.index('local gui = build(themeFor(nil))')
body = src[a:b]
head = '''local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local old = game.StarterGui:FindFirstChild("_LoadPreview")
if old then old:Destroy() end
'''
tail = f'''
local gui = build("{theme}")
gui.Name = "_LoadPreview"
gui.Bg.BarBack.Fill.Size = UDim2.fromScale({prog}, 1)
gui.Bg.BarBack.Pct.Text = "{int(prog*100)}%"
gui.Bg.Sub.Text = "Arriving..."
gui.Parent = game.StarterGui
return "preview {theme}: " .. #gui:GetDescendants() .. " objects"
'''
open(out, 'w', encoding='utf-8', newline='\n').write(head + body + tail)
print(out, len(head + body + tail))
