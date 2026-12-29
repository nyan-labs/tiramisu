---@alias tiramisu.Parser.Error { pos: tiramisu.ds.Position, token: tiramisu.Tokenizer.Token?, message: string }

---@alias tiramisu.Parser.MatchWhen { pattern: tiramisu.Parser.ExprPos, guard: tiramisu.Parser.ExprPos?, body: tiramisu.Parser.ExprPos }

---@alias tiramisu.Parser.StructField { name: string, typedef: string?, value: tiramisu.Parser.ExprPos? }

---@alias tiramisu.Parser.Expr
---| { type: "local", name: string, typedef: string, value: tiramisu.Parser.ExprPos }
---| { type: "match", condition: tiramisu.Parser.ExprPos, when: tiramisu.Parser.MatchWhen[] }
---| { type: "if", condition: tiramisu.Parser.ExprPos, body: tiramisu.Parser.ExprPos, else_body: tiramisu.Parser.ExprPos? }
---| { type: "while", condition: tiramisu.Parser.ExprPos, body: tiramisu.Parser.ExprPos }
---| { type: "struct", name: string, fields: tiramisu.Parser.StructField[] }
---|
---| { type: "const", kind: "int"|"float"|"boolean"|"string"|"identifier", value: string }
---| { type: "block", exprs: tiramisu.Parser.ExprPos[] }
---|
---| { type: "binop", op: "call", left: tiramisu.Parser.ExprPos }
---| { type: "binop", op: "self_call", left: tiramisu.Parser.ExprPos, right: tiramisu.Parser.ExprPos }
---| { type: "binop", op: "equal", left: tiramisu.Parser.ExprPos, right: tiramisu.Parser.ExprPos }
---| { type: "binop", op: "or", left: tiramisu.Parser.ExprPos, right: tiramisu.Parser.ExprPos }
---| { type: "binop", op: "and", left: tiramisu.Parser.ExprPos, right: tiramisu.Parser.ExprPos }
---| { type: "binop", op: "not", right: tiramisu.Parser.ExprPos }

---@alias tiramisu.Parser.ExprPos { expr: tiramisu.Parser.Expr, pos: tiramisu.ds.Position  }
---@alias tiramisu.Parser.Exprs tiramisu.Parser.ExprPos[]

local inspect = require("libs.inspect")

---@class tiramisu.Parser
---@field errors tiramisu.Parser.Error[]
---@field tokens tiramisu.Tokenizer.Tokens
local Parser = {}
Parser.__index = Parser

function Parser.new(tokens)
	local self = {}

	---@type tiramisu.Parser.Error[]
	self.errors = {}

	self.tokens = tokens

	self.i = 1

	return setmetatable(self, Parser)
end

---@return boolean success, tiramisu.Parser.Exprs tokens
function Parser:parse()
	self.errors = {}

  self.i = 1

  ---@type tiramisu.Parser.Exprs
  local exprs = {}

  while not self:is_eof() do
    local expr = self:parse_expression()

    -- print("parsing", self.i, self:peek())

    if expr == nil then goto continue end

    table.insert(exprs, expr)

    ::continue::
  end

  if #self.errors == 0 then
		return true, exprs
	else
		return false, self.errors
	end
end

---@return tiramisu.Parser.ExprPos? expr
function Parser:parse_expression()
  local token = self:peek()
	local end_position = self:start_position()

  if self:check { type = "separator" } then
    self:advance()
    return nil
  end

  if self:check { type = "keyword", value = "local" } then
    self:advance()

    local identifier = self:expect_identifier()

    local type_name = "Dynamic"
		if self:check { type = "operator", value = ":" } then
			self:advance()
			type_name = self:parse_type() or type_name
		end

    if not self:check { type = "operator", value = "=" } then
      return {
				expr = {
					type    = "variable",
					name    = identifier,
					typedef = type_name,
					value   = nil
				},
				pos = end_position()
			}
    end

    self:advance()

    local value = self:parse_expression()

    return {
			expr = {
				type    = "variable",
				name    = identifier,
				typedef = type_name, -- FIXME: not sure if this needs more type information (maybe can just look it up?)
				value   = value
			},
			pos = end_position()
		}
  end

  if self:check { type = "keyword", value = "if" } then
    return self:parse_if()
  end

  if self:check { type = "keyword", value = "struct" } then
    self:advance()

    local name = self:expect_identifier()

    if not self:expect { type = "operator", value = "{" } then
			return {
				expr = { type = "struct", name = name },
				pos = end_position()
			}
		end

    self:advance()

		--TODO: do field parse
    while not self:is_eof() and not self:check { type = "operator", value = "}" } do
      self:advance()
    end

    if self:expect { type = "operator", value = "}" } then self:advance() end

    return {
			expr = { type = "struct", name = name, fields = {} },
			pos = end_position()
		}
  end

  return self:parse_postfix()
end

---@return tiramisu.Parser.ExprPos? expr
function Parser:parse_if()
	local end_position = self:start_position();
	self:advance() -- skip if/elseif

	local condition, _ = self:parse_expression()
	if self:check { type = "keyword", value = "then" } then
		self:advance();
	else
		self:error("expected `then`", self:peek(-1));
		--self:error("if statement must have a body", nil, self:between_positions(token.pos, self:peek(-1).pos))
	end;

	----------------------------------------------------------------------------

	local block = self:parse_block()
	local else_block;

	if self:check { type = "keyword", value="elseif" } then
		local nested = self:parse_if();
		else_block = { expr = { type = "block", exprs = { nested } }, pos = nested.pos };
	else
		-- handle else branch
		if self:check { type = "keyword", value="else" } then
			self:advance();
			else_block = self:parse_block();
		end;

		-- end
		if self:check { type = "keyword", value = "end"} then
			self:advance();
		else
			self:error("expected `end`", self:peek(-1));
		end;
	end;

	return {
		expr = { type = "if", condition = condition, body = block, else_body = else_block },
		pos = end_position()
	}
end

---@return tiramisu.Parser.ExprPos? expr
function Parser:parse_postfix()
  local expr = self:parse_primitive()
	local end_position = self:start_position()

  if expr == nil then
    return nil
  end

  if self:check { type = "operator", value = "=" } then
    self:advance()

    local value = self:parse_expression()

    return {
			expr = { type = "binop", left = expr, op = "assign", right = value },
			pos = end_position()
		}
  end

  if self:check { type = "operator", value = "{" } then
    self:advance()

    -- todo

    self:expect { type = "operator", value = "}" }
    self:advance()

    return {
			expr = { type = "binop", left = expr, op = "construct", right = {} }, --FIXME: dont use binop
			pos = end_position()
		}
  end

  if self:check { type = "operator", value = ":" } then
    self:advance()

    local name = self:parse_postfix()

    return {
			expr = { type = "binop", left = expr, op = "self_call", right = name }, --FIXME: dont use binop
			pos = end_position()
		}
  end

  if self:check { type = "operator", value = "." } then
    self:advance()

    local right
		if self:check { type = "int" } then
			local index = self:peek().token.value

			right = index
		else right = self:parse_postfix() end

    return {
			expr = { type = "binop", left = expr, op = "field", right = right }, --FIXME: dont use binop
			pos = end_position()
		}
  end

  if self:check { type = "operator", value = "(" } then
    self:advance()

		local arguments = self:parse_arguments()

    self:expect { type = "operator", value = ")" }
    self:advance()

    return {
			expr = { type = "binop", left = expr, op = "call", right = arguments }, --FIXME: dont use binop
			pos = end_position()
		}
  end

  return expr
end

---@return tiramisu.Parser.ExprPos? expr
function Parser:parse_primitive()
  local token = self:peek()
	local end_position = self:start_position()

  if
    self:check { type = "string" } or
    self:check { type = "int" } or
    self:check { type = "float" } or
    self:check { type = "boolean" } or
    self:check { type = "identifier" }
  then
    self:advance()

    local type = token.token.type
    local value = token.token.value

    return {
			expr = { type = "const", kind = type, value = value },
			pos = end_position()
		}
  end

  self:error("unparsed token " .. token.token.type .. " `" .. token.token.value .. "`", token)
	self:advance()
	return nil
end

---@return tiramisu.Parser.ExprPos? expr
function Parser:parse_block()
	local exprs = {}

	local pos_start = self:peek(-1).pos

	while not self:is_eof() and not self:check { type = "keyword", value = "end" }
		and not self:check { type = "keyword", value = "end"   }
		and not self:check { type = "keyword", value ="elseif" } 
		and not self:check { type = "keyword", value = "else"  } do
		local expr = self:parse_expression()

		table.insert(exprs, expr)
	end

	-- print(pos_end)
	local pos_end = self:peek() and self:peek().pos or pos_start
	--self:advance()

	local pos = {
		file = pos_start.file,
		min = pos_start.min,
		max = pos_end.max
	}

	return {
		expr = { type = "block", exprs = exprs },
		pos = pos
	}
end


---@return tiramisu.Parser.ExprPos[] arguments
function Parser:parse_arguments()
	local arguments = {}

	while not self:is_eof() and not self:check { type = "operator", value = ")" } do
		local argument = self:parse_expression()

		table.insert(arguments, argument)

		if self:check { type = "operator", value = "," } then
			self:advance()
		else break end
	end

	return arguments
end

---@return string? type_name, tiramisu.ds.Position? pos
function Parser:parse_type()
	if not self:expect { type = "identifier" } then return end

	local token = self:peek()
	local type_name = token.token.value
	local pos = token.pos
	self:advance()

  return type_name, pos
end

---@return string identifier, tiramisu.ds.Position? pos
function Parser:expect_identifier()
  local ok = self:expect { type = "identifier" }
	if not ok then return "" end

  local token = self:peek()
	local name = token.token.value
	local pos = token.pos
  self:advance()

  return name, pos
end

---@param do_error boolean
---@param target tiramisu.Tokenizer.TokenPos
---@param condition tiramisu.Tokenizer.Token
function Parser:expect_or_check(do_error, target, condition)
	if target == nil or target.token == nil then
		return false
	end

	-- TODO: util func for checking table equality?
  for condition_key, condition_value in pairs(condition) do
		local target_value = target.token[condition_key]

    if condition_value ~= target_value then
      if do_error then self:error("expected " .. condition_key .. " = `" .. condition_value .. "`, got `" .. target_value .. "`", target) end

			return false
    end

--     ::continue::
  end

  return true
end

---@param self tiramisu.Tokenizer.TokenPos | tiramisu.Parser
---@param condition tiramisu.Tokenizer.Token
function Parser:check(condition)
	-- basically lets you do check { type = "keyword", value = "meow" }
	local is_from_self = self.token ~= nil

	---@type tiramisu.Tokenizer.TokenPos
	local token = is_from_self and self or self:peek()

	return self:expect_or_check(false, token, condition)
end

---@param self tiramisu.Tokenizer.TokenPos | tiramisu.Parser
---@param condition tiramisu.Tokenizer.Token
function Parser:expect(condition)
	-- basically lets you do self.expect { type = "keyword", value = "meow" }
	local is_from_self = self.token ~= nil

	---@type tiramisu.Tokenizer.TokenPos
	local token = is_from_self and self or self:peek()

	return self:expect_or_check(true, token, condition)
end

--TODO: make a way (use lua `debug`) to see who called this function, so we know the origin of the error
---@param message string
---@param pos tiramisu.ds.Position?
---@param token tiramisu.Tokenizer.TokenPos?
function Parser:error(message, token, pos)
	---@type tiramisu.Parser.Error
	local error_message = {
		message = message,
		token = token and token.token or nil,
		pos = pos or (token and token.pos or self:peek().pos)
	}

	table.insert(self.errors, error_message)
end

---@param file string
---@param min integer
---@param max integer
---@return tiramisu.ds.Position
function Parser:position(file, min, max)
	return {
		file = file or "<unknown>",
		min = min,
		max = max or min
	}
end

--- a position between `from` and `to`, if `to` is nil, we use the max of `from`
---@param from tiramisu.ds.Position
---@param to? tiramisu.ds.Position
---@return tiramisu.ds.Position
function Parser:between_positions(from, to)
	local source = from.file

	return {
		file = source,
		min = from.min,
		max = to and to.max or from.min
	}
end

---@param from? tiramisu.ds.Position
---@return fun(to?: tiramisu.ds.Position): tiramisu.ds.Position
function Parser:start_position(from)
	from = from or self:peek(math.min(0, #self.tokens - self.i)).pos -- FIXME: use is_eof
	local source = from.file

	return function(to)
		to = to or self:peek(math.min(0, #self.tokens - self.i)).pos
		return {
			file = source,
			min = from.min,
			max = to.max
		}
	end
end

function Parser:peek(offset)
  offset = offset or 0
  local at = self.i + offset
  --print("accessing at " .. self.input:sub(at, at + 5) .. " (" .. at .. ")")

  local token = self.tokens[at]

  return token
end

function Parser:advance()
  self.i = self.i + 1
end

function Parser:is_eof(i)
  return i or self.i > #self.tokens
end

return Parser

