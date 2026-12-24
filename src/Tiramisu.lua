local inspect = require("libs.inspect")

local Context = require("src.Context")
local Tokenizer = require("src.Tokenizer")
local Parser = require("src.Parser")
local Transpiler = require("src.Transpiler")

local Flags = require("src.utils.Flags")
local Logger = require("src.utils.Logger")

local File = require("src.utils.File")

---@class tiramisu.Tiramisu
local Tiramisu = {}
Tiramisu.__index = Tiramisu

Tiramisu.version = "1.0.0-alpha"

Tiramisu.logger = Logger.new { name = "Tiramisu" }

Tiramisu.flags = Flags {
	{"-h", "--help"},

	{"-V", "--verbose"},
	{"-v", "--version"},

	{"-e", "--eval"}
}

---@return tiramisu.Tiramisu
function Tiramisu.new()
	return setmetatable({}, Tiramisu)
end

function Tiramisu:parse_args(arg)
	local args = {unpack(arg, 1, #arg)}
	local rest = {}

	for _, arg in pairs(args) do
		local key, value = arg:match "^(%-?%-[_%-%.%w]+)%=?(.-)%s-$" -- `key=value` or `key`

		if key == nil then
			table.insert(rest, arg)
			goto continue
		end

		if value == "" or value == "1" or value == "true" then
			value = true
	 	elseif value == "0" or value == "false" then
			value = false
		end

		if self.flags:get(key) ~= nil then
			self.flags:set(key, value)
		end

		::continue::
	end

	return rest
end

-- faggotness
local heading = "•ω• tiramisu"

function Tiramisu:main(arg)
	local rest = self:parse_args(arg)

	if self.flags["--version"] then
		print(self.version)
		
		return
	end

	if #arg == 0 or self.flags["--help"] then
		print(heading .. " " .. self.version)

		for key, value in pairs(self.flags) do
			print("\t" .. table.concat(key, ", "))
		end
		
		return
	end

	local source = "(command line)"
	local input = self.flags["--eval"]

	if not input then
		local file_path = rest[1]
		local exists, file_contents = File.get_contents(file_path)
	
		if not exists then
			error(("file `%s` does not exist"):format(file_path))
		end

		source = file_path
		input = file_contents
	end

	if not input then
		error("empty input, nothing to do")
	end

	if type(input) ~= "string" then
		error("input type invalid! are you doing --eval \"...\" instead of --eval=\"...\"?") -- this sounds ridiculous, might allow `--flag value` atp
	end

	local context = Context.from_source_content(source, input)

	local success, errors = context:tokenize()
	if not success then
		print(inspect(errors))
		return
	end
	if self.flags["--verbose"] then
		print(inspect(context.tokens))
	end

	local success, errors = context:parse()
	if not success then
		for i, e in pairs(errors) do
			print(inspect(e))

			print("`" .. input:sub(e.pos.min - 25, e.pos.min-1) .. string.char(27) .. "[4;31m" .. input:sub(e.pos.min, e.pos.max) .. string.char(27) .. "[0m" .. input:sub(e.pos.max+1, e.pos.max + 25)  .. "`" .. "\n")
		end
-- 		print(inspect(errors), #errors)
		return
	end
	if self.flags["--verbose"] then
		print(inspect(context.exprs))
	end

	local out = Transpiler.new():transpile(context.exprs)
	print(out)
end

return Tiramisu
