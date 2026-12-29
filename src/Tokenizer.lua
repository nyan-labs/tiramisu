---@alias tiramisu.Tokenizer.Error { pos: tiramisu.ds.Position, message: string }

---@alias tiramisu.Tokenizer.Separator "\n"|";"

--- these are like mostly "statement" keywords (tiramisu is expr-in-expr)
---@alias tiramisu.Tokenizer.Keyword
---| "if"
---| "elseif"
---| "else"
---| "match"
---| "local"
---| "function"
---| "for"
---| "struct"
---| "implement"
---|
---| "in"
---| "as"
---|
---| "then"
---| "do"
---| "when"
---| "end"

---@alias tiramisu.Tokenizer.Operator
---| ":"
---| "="
---|
---| "{"
---| "}"
---| "("
---| ")"
---| "["
---| "]"
---|
---| "#"
---|
---| "."
---| ","
---| "+"
---| "-"
---| "%"
---| "*"
---| "/"
---| "^"
---| "?"

-- just aliasing for the sake of it lol
---@alias tiramisu.Tokenizer.Identifier string
---@alias tiramisu.Tokenizer.String string
---@alias tiramisu.Tokenizer.Boolean "true" | "false"
---@alias tiramisu.Tokenizer.Int string
---@alias tiramisu.Tokenizer.Float string

---@alias tiramisu.Tokenizer.Token
---| { type: "separator",  value: tiramisu.Tokenizer.Separator }  |
---| { type: "keyword",    value: tiramisu.Tokenizer.Keyword }    |
---| { type: "operator",   value: tiramisu.Tokenizer.Operator }   |
---| { type: "identifier", value: tiramisu.Tokenizer.Identifier } |
---| { type: "string",     value: tiramisu.Tokenizer.String }     |
---| { type: "boolean",    value: tiramisu.Tokenizer.Boolean }    |
---| { type: "int",        value: tiramisu.Tokenizer.Int }        |
---| { type: "float",      value: tiramisu.Tokenizer.Float }      |

---@alias tiramisu.Tokenizer.TokenPos { token: tiramisu.Tokenizer.Token, pos: tiramisu.ds.Position }
---@alias tiramisu.Tokenizer.Tokens tiramisu.Tokenizer.TokenPos[]


---@class tiramisu.Tokenizer
---@field errors tiramisu.Tokenizer.Error[]
---@field source string
---@field content string
local Tokenizer = {}
Tokenizer.__index = Tokenizer

---@type tiramisu.Tokenizer.Keyword[]
Tokenizer.keywords = {
	"if", "else", "elseif", "match", "local", "function", "for", "struct", "implement",

	"in", "as",

	"then", "do", "when", "end",
}

---@type tiramisu.Tokenizer.Operator[]
Tokenizer.operators = {
	":", "=",
	"{", "}", "(", ")", "[", "]",

	"#",
	",", ".", "+", "-", "%", "*", "/", "^", "?"
}

Tokenizer.number_pattern = "%d"
Tokenizer.string_pattern = "[%w_]"

Tokenizer.multiline_bracket_pattern = "%[(%=*)%[(.*)%](%=*)%]" -- for [[strings and comments]], [=[also like this too!!]=]

---@param source string
---@param content string
function Tokenizer.new(source, content)
	local self = {}

	---@type tiramisu.Tokenizer.Error[]
	self.errors = {}

	self.i = 1

	---@type string
	self.source = source or "<unknown>"
	self.content = content

	return setmetatable(self, Tokenizer)
end

---@return boolean success, tiramisu.Tokenizer.Tokens|tiramisu.Tokenizer.Error[] tokens
function Tokenizer:tokenize()
	self.errors = {}

	---@type tiramisu.Tokenizer.Tokens
	local tokens = {}

	self.i = 1

	while not self:is_eof() do
		local min = self.i

		---@type tiramisu.Tokenizer.Token?
		local token = self:parse_token()

		local max = self.i

		local pos = self:position(self.source, min, max)

		-- print("tokenizing", self.i, self:peek())

		if token == nil then goto continue end

		table.insert(tokens, {
			token = token,
			pos = pos
		})

		::continue::
	end

	if #self.errors == 0 then
		return true, tokens
	else
		return false, self.errors
	end
end

-- statementless,
-- yes we are doing expr-in-expr, deal with it :3
---@return tiramisu.Tokenizer.Token? token
function Tokenizer:parse_token()
	local char = self:peek()

	-- looky for comment
	if char == "-" and self:peek(1) == "-" then
		self:advance()
		self:advance()

		-- oooooh, we found a multiline!
		if self:peek() == "[" then
			local s = self:parse_squarebracket()

			s = s:gsub("--$", "") -- remove possible trailing comment for `--[[\n--]]` cases
		else -- aw, boring!
			while not self:is_eof() and self:peek() ~= "\n" do
				self:advance()
			end
		end

		return nil
	end

	-- ignore stinky whitespaces
	if char:match("%s") then
		self:advance()
		return nil
	end

	-- important for stacking separate exprs on a single line
	if char == "\n" or char == ";" then
		self:advance()
		return { type = "separator", value = char }
	end


	-- insert primitives

	if char == [["]] or char == [[']] or char == "[" then
		return self:parse_string()
	elseif
		char:match(self.number_pattern) or -- 123
		(char == "." and self:peek(1):match(self.number_pattern)) or -- .123
		(char == "0" and (self:peek(1) == "x" or self:peek(1) == "b" or self:peek(1) == "o")) -- 0xbababa, 0b1000011, 0o01234567
	then
		return self:parse_number()
	elseif char:match(self.string_pattern) then
		return self:parse_identifier()
	end

	return self:parse_operator()
end

--[[
match creature when .Kitty(kitty) do print "faggot" end

match creature
	when Animal.Kitty(kitty) if kitty == "waow" do print "waow"
	when Animal.Kitty(kitty) do print "faggot"
	when _ do print "faggot"
end]]

-- yes im aware lookup table is more efficient, its just not worth it
---@return tiramisu.Tokenizer.Token token
function Tokenizer:parse_identifier()
	local name = ""
	while not self:is_eof() do
		local c = self:peek()

		if not c:match(self.string_pattern) then break end

		name = name .. c

		self:advance()
	end

	if name == "true" then
		return { type = "boolean", value = "true" }
	end
	if name == "false" then
		return { type = "boolean", value = "false" }
	end

	for _, n in pairs(self.keywords) do
		if n == name then
			return { type = "keyword", value = name }
		end
	end

	return { type = "identifier", value = name }
end

---@return tiramisu.Tokenizer.Token
function Tokenizer:parse_number()
	local n = ""
	local has_dot = false

	local number_type = nil
	if self:peek() == "0" and (self:peek(1) == "x" or self:peek(1) == "b" or self:peek(1) == "o") then
		self:advance()
		number_type = self:peek(); self:advance()
	end

	while not self:is_eof() do
		local c = self:peek()

		if     number_type == "x" and not c:match("[abcdef1234567890]") then
			self:error("invalid hexadecimal number")
			goto continue
		elseif number_type == "b" and not c:match("[01]") then
			self:error("invalid binary number")
			goto continue
		elseif number_type == "o" and not c:match("[01234567]") then
			self:error("invalid octal number" .. self.i)
			goto continue
		end

		if c == "." then
			if has_dot then
				self:error("invalid number (extra dot)")
				goto continue
			end

			has_dot = true
		elseif not c:match(self.number_pattern) then
			break
		end

		n = n .. c

		::continue::

		self:advance()
	end

	return { type = has_dot and "float" or "int", value = n }
end

---@return tiramisu.Tokenizer.Token
function Tokenizer:parse_string()
	local quote = self:peek()

	if quote == "[" then
		local s = self:parse_squarebracket()
		return { type = "string", value = s }
	end

	self:advance()

	local s = ""

	while not self:is_eof() do
		local c = self:peek()

		-- escaping? who dat!
		if c == quote then
			break
		end

		s = s .. c

		self:advance()
	end

	if self:peek() ~= quote then
		self:error("unclosed string")
	end

	self:advance()

	return { type = "string", value = s }
end

-- yes im aware lookup table is more efficient, its just not worth it
---@return tiramisu.Tokenizer.Token?
function Tokenizer:parse_operator()
	local c = self:peek()

	local found = false
	for _, o in pairs(self.operators) do
		if o == c then
			found = true
		end
	end

	if found then
		self:advance()
		return { type = "operator", value = c }
	else
		self:error("unknown operator " .. c)
		self:advance()
	end
end

---@return string snippet
function Tokenizer:parse_squarebracket()
	local from, to = self.content
		:sub(self.i, #self.content)
		:find "^%b[]"

	-- offset it so we can actualy use it
	from = self.i + from
	to = self.i + to

	local snippet = self.content:sub(from - 1, to - 1)

	snippet = snippet:gsub(self.multiline_bracket_pattern, "%2")

	self.i = to

	return snippet
end

---@param message string
---@param pos tiramisu.ds.Position?
function Tokenizer:error(message, pos)
	---@type tiramisu.Tokenizer.Error
	local error_message = {
		message = message,
		pos = pos or self:position(nil, self.i, self.i)
	}

	table.insert(self.errors, error_message)
end

---@deprecated
---@param type string
---@param ... any
---@return tiramisu.Tokenizer.Token
function Tokenizer:make(type, ...)
	return {
		type = type,
		value = { ... }
	}
end

---@return string
function Tokenizer:peek(offset)
	offset = offset or 0
	local at = self.i + offset

	local char = self.content:sub(at, at)

	return char
end

---@param file string
---@param min integer
---@param max integer
---@return tiramisu.ds.Position
function Tokenizer:position(file, min, max)
	return {
		file = file or self.source,
		min = min,
		max = max or min
	}
end

---@return nil
function Tokenizer:advance()
	self.i = self.i + 1
end

---@return boolean
function Tokenizer:is_eof()
	return self.i > #self.content
end

return Tokenizer
