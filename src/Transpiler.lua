local inspect = require "libs.inspect"

---@class tiramisu.Transpiler
local Transpiler = {}
Transpiler.__index = Transpiler

function Transpiler.new()
	local self = setmetatable({}, Transpiler)

	return self
end

---@param ast tiramisu.Parser.Exprs
---@param language? "lua"
function Transpiler:transpile(ast, language)
	if not self then self = setmetatable{} end

	if not language then language = "lua" end -- we'll have to have different transpilers for this lol

	return self:parse_body(ast)
end

---@param stmt tiramisu.Parser.ExprPos
function Transpiler:parse_statement(stmt)
	local pos = stmt.pos
	local stmt = stmt.expr

	if stmt.type == "if" then
		local condition = self:parse_expr(stmt.condition)
		local block = self:parse_expr(stmt.body)
	
		return ("if %s then %s end"):format(condition, block)
	elseif stmt.type == "binop" then
		local left = stmt.left
		local op = stmt.op
		local right = stmt.right

		if op == "call" then
			local name = self:parse_expr(left)

			local arguments = {}
			for _, e in pairs(right) do
				table.insert(arguments, self:parse_expr(e --[[@as tiramisu.Parser.ExprPos]]))
			end

			return ("%s(%s)"):format(name, table.concat(arguments, ", "))
		end
	elseif stmt.type == "variable" then
		local name = stmt.name
		local value = stmt.value and self:parse_expr(stmt.value --[[@as tiramisu.Parser.ExprPos]]) or nil

		if value then
			return ("local %s = %s"):format(name, value)
		else
			return ("local %s"):format(name)
		end
	end

	return ("--[[unparsed stmt of %s: %s]]"):format(stmt and stmt.type or "?", stmt and inspect(stmt.value, { depth = 2, newline = " ", indent = "" }) or "?")
end

---@param expr tiramisu.Parser.ExprPos
function Transpiler:parse_expr(expr)
	if expr.pos == nil or expr.expr == nil then error("expected tiramisu.Parser.ExprPos, got " .. inspect(expr)) end

	local pos = expr.pos
	---@type tiramisu.Parser.Expr
	local e = expr.expr

	-- print(">>", inspect(e))
	if e.type == "const" then
		local kind = e.kind
		local value = e.value

		if kind == "string" then
			return ("%q"):format(value)
		elseif kind == "identifier" or kind == "number" then
			return e.value
		else return ("--[[expr const of %s]] nil"):format(kind) end
	elseif e.type == "block" then
		return self:parse_body(e.exprs)
	end

	return ("--[[unparsed expr of %s: %s]] nil"):format(e and e.type or "?", e and inspect(e, { depth = 2, newline = " ", indent = "" }) or "?")
end

function Transpiler:parse_block(expr, sep)
	local type = expr.type

	if type == "block" then
		return self:parse_body(expr.value, sep)
	end
end

---@param exprs tiramisu.Parser.Exprs
---@param sep? "\n"|";"
function Transpiler:parse_body(exprs, sep)
	local lines = {}

	for i, stmt in pairs(exprs) do
		table.insert(
			lines,
			self:parse_statement(stmt)
		)
	end

	return table.concat(lines, sep or "\n")
end


return Transpiler
