return function(fields, class)
	for key, value in class do
		if key ~= "new" and fields[key] == nil then
			fields[key] = value
		end
	end
	return fields
end
