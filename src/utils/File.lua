local File = {}

function File.get_contents(path)
  if path == nil then
		return false, nil
  end

  local f = io.open(path, "rb")
  if f then 
    local contents = f:read "*a"
    f:close()
  	return true, contents
  end

	return false, nil
end

return File
