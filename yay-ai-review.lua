-- yay-ai-review.lua — yay 13+ Lua hook that runs an AI security review of an
-- AUR build recipe (PKGBUILD + .install) before yay builds it.
--
-- Install this file at ~/.config/yay/yay-ai-review.lua and add the line
--     require("yay-ai-review")
-- to your ~/.config/yay/init.lua.
--
-- It registers the AURPreInstall hook, which fires once per AUR package base
-- AFTER the PKGBUILD is downloaded but BEFORE any clean/diff/edit/build step —
-- so nothing in the recipe has executed yet. We deliberately do NOT use
-- AURPostDownload, which would expose the downloaded upstream source; this hook
-- reviews only the build recipe.
--
-- All policy (backend, model, blocking threshold) lives in the reviewer script
-- and its config file. This hook just runs the script and honors its ACTION.

local function resolve_bin()
  local override = os.getenv("YAY_AI_REVIEW_BIN")
  if override and #override > 0 then
    return override
  end
  return (os.getenv("HOME") or "") .. "/.local/bin/yay-ai-review"
end

yay.create_autocmd("AURPreInstall", {
  desc = "AI security review of AUR PKGBUILD + .install before build",
  callback = function(event)
    local dir = event.data.dir
    if not dir or #dir == 0 then
      yay.log.warn("yay-ai-review: no build directory for " .. tostring(event.match))
      return
    end

    yay.log.info("yay-ai-review: scanning " .. event.match)

    -- The script streams its findings to stderr (visible to the user) and
    -- prints only the machine-readable VERDICT=/ACTION= lines to stdout, which
    -- io.popen captures here.
    local cmd = string.format("%q %q", resolve_bin(), dir)
    local pipe = io.popen(cmd, "r")
    if not pipe then
      yay.log.warn("yay-ai-review: could not run reviewer (advisory) for " .. event.match)
      return
    end
    local out = pipe:read("*a") or ""
    pipe:close()

    local verdict = out:match("VERDICT=(%u+)") or "ERROR"
    local action = out:match("ACTION=(%a+)") or "warn"

    if verdict == "DANGEROUS" then
      yay.log.error("yay-ai-review: " .. event.match .. " flagged DANGEROUS")
    elseif verdict == "SUSPICIOUS" then
      yay.log.warn("yay-ai-review: " .. event.match .. " flagged SUSPICIOUS")
    elseif verdict == "ERROR" then
      yay.log.warn("yay-ai-review: " .. event.match .. " could not be reviewed (advisory)")
    else
      yay.log.info("yay-ai-review: " .. event.match .. " passed")
    end

    -- Blocking is opt-in via the script's BLOCK config; the hook just obeys it.
    if action == "block" then
      yay.abort(event.match .. ": yay-ai-review verdict " .. verdict)
    end
  end,
})
