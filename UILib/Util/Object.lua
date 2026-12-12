-- Builds an instance table: copies the class's methods onto `fields` (without
-- overwriting fields already set) and keeps the class as a fallback __index so
-- methods attached to the class later (e.g. Dropdown.SetEnabled) still resolve.
return function(fields, class)
	fields = fields or {}
	for key, value in class do
		if key ~= "new" and fields[key] == nil then
			fields[key] = value
		end
	end
	if getmetatable(fields) == nil then
		setmetatable(fields, { __index = class })
	end
	return fields
end
