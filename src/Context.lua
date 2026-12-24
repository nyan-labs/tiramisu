local Tokenizer = require "src.Tokenizer"
local Parser = require "src.Parser"
local Transpiler = require "src.Transpiler"

---@class tiramisu.Context
---@field source string
---@field content string
---@field tokens tiramisu.Tokenizer.Tokens
---@field exprs table
local Context = {}
Context.__index = Context

---@param source string
---@param content string
---@return tiramisu.Context
function Context.from_source_content(source, content)
	return setmetatable({
		source = source,
		content = content
	}, Context)
end

function Context:tokenize()
	local tokenizer = Tokenizer.new(self.source, self.content)

	local success, tokens = tokenizer:tokenize()
	if success then self.tokens = tokens end

	---@diagnostic disable-next-line
	tokenizer = nil

	return success, tokens
end

function Context:parse()
	local parser = Parser.new(self.tokens)

	local success, exprs = parser:parse()
	if success then self.exprs = exprs end

	---@diagnostic disable-next-line
	parser = nil

	return success, exprs
end

function Context:transpile()
	local output = Transpiler:to_lua(self)
	return output
end

return Context
