-- Test helper: loads the blazon addon (hard dependency of the UI). Not a test (name does not match test_*.lua).
-- Looks at BLAZON_PATH first, then a sibling checkout (main checkout or a worktree).
local M = {}

function M.new(scriptPath)
  local root = scriptPath:match("^(.*)[/\\]") or "."
  local t = {}

  function t.blazon_dir()
    local candidates = { os.getenv("BLAZON_PATH") }
    for _, rel in ipairs({ "/../../blazon/blazon/", "/../../../../blazon/blazon/" }) do
      candidates[#candidates + 1] = root .. rel
    end
    for _, dir in ipairs(candidates) do
      dir = dir:gsub("[/\\]*$", "/")
      local toc = io.open(dir .. "blazon.toc", "r")
      if toc then
        toc:close()
        return dir
      end
    end
    error("blazon not found: set BLAZON_PATH to the blazon addon folder or check out addons/blazon next to fundraiser")
  end

  --- Install Blazon's frame fakes (CreateFrame, UIParent) and load blazon in its TOC order.
  function t.load_blazon()
    local dir = t.blazon_dir()
    local env = dofile(dir .. "../tests/fakes.lua").install()
    local toc = assert(io.open(dir .. "blazon.toc", "r"))
    local files = {}
    for line in toc:lines() do
      line = line:gsub("\r$", "")
      if line:match("%.lua$") and not line:match("^#") then
        files[#files + 1] = line
      end
    end
    toc:close()
    Blazon, BZ = nil, nil
    for _, file in ipairs(files) do
      dofile(dir .. (file:gsub("\\", "/")))
    end
    return Blazon, env
  end

  return t
end

return M
