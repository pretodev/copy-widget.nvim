local select = require("copy-widget.select")

-- Helper: given a multi-line string, join lines with "\n" and return the text
-- plus a lookup function that converts (row, col) to a 1-based offset.
-- row is 1-based, col is 1-based.
local function make_text(str)
  -- Dedent: remove leading newline if present
  if str:sub(1, 1) == "\n" then
    str = str:sub(2)
  end
  return str
end

-- Helper: find the 1-based offset of the first occurrence of `needle` in `text`.
local function offset_of(text, needle)
  local pos = text:find(needle, 1, true)
  assert(pos, "needle not found: " .. needle)
  return pos
end

-- Helper: extract the substring selected by a range result.
local function selected(text, range)
  assert(range, "expected a range, got nil")
  return text:sub(range.start_offset, range.end_offset)
end

--------------------------------------------------------------------------------
-- is_open_bracket / is_close_bracket / is_match
--------------------------------------------------------------------------------
describe("bracket utilities", function()
  it("identifies open brackets", function()
    assert.is_true(select.is_open_bracket("("))
    assert.is_false(select.is_open_bracket(")"))
    assert.is_false(select.is_open_bracket("["))
    assert.is_false(select.is_open_bracket("{"))
    assert.is_false(select.is_open_bracket("a"))
  end)

  it("identifies close brackets", function()
    assert.is_true(select.is_close_bracket(")"))
    assert.is_false(select.is_close_bracket("("))
    assert.is_false(select.is_close_bracket("]"))
    assert.is_false(select.is_close_bracket("}"))
  end)

  it("matches bracket pairs", function()
    assert.is_true(select.is_match("(", ")"))
    assert.is_false(select.is_match("(", "]"))
    assert.is_false(select.is_match("[", ")"))
  end)
end)

--------------------------------------------------------------------------------
-- is_identifier_char
--------------------------------------------------------------------------------
describe("is_identifier_char", function()
  it("accepts letters, digits, underscores, dots", function()
    assert.is_true(select.is_identifier_char("a"))
    assert.is_true(select.is_identifier_char("Z"))
    assert.is_true(select.is_identifier_char("0"))
    assert.is_true(select.is_identifier_char("_"))
    assert.is_true(select.is_identifier_char("."))
  end)

  it("rejects spaces, brackets, colons", function()
    assert.is_false(select.is_identifier_char(" "))
    assert.is_false(select.is_identifier_char("("))
    assert.is_false(select.is_identifier_char(")"))
    assert.is_false(select.is_identifier_char(":"))
    assert.is_false(select.is_identifier_char("\n"))
  end)
end)

--------------------------------------------------------------------------------
-- find_backward
--------------------------------------------------------------------------------
describe("find_backward", function()
  it("finds the widget name and bracket for a simple widget", function()
    local text = "Text('hello')"
    -- cursor inside the parens, e.g. on 'h' at offset 7
    local result = select.find_backward(text, 6)
    assert.is_not_nil(result)
    assert.are.equal(1, result.name_start)
    assert.are.equal(5, result.bracket_pos) -- '(' is at position 5
  end)

  it("skips matched bracket pairs", function()
    local text = "Scaffold(body: Text('hi'))"
    -- cursor on ')' of Text at offset 25, search from 24
    local inner = select.find_backward(text, 20)
    assert.is_not_nil(inner)
    assert.are.equal("Text", text:sub(inner.name_start, inner.bracket_pos - 1))
  end)

  it("finds the outermost widget when searching from outside inner parens", function()
    local text = "Scaffold(body: Text('hi'))"
    -- cursor on 'b' of 'body' at offset 10
    local result = select.find_backward(text, 9)
    assert.is_not_nil(result)
    assert.are.equal(1, result.name_start)
    assert.are.equal(9, result.bracket_pos) -- '(' of Scaffold
  end)

  it("handles generic types with angle brackets", function()
    local text = "ListView<String>(children: [])"
    local result = select.find_backward(text, 18)
    assert.is_not_nil(result)
    assert.are.equal(1, result.name_start)
  end)

  it("returns nil when no bracket is found", function()
    local text = "just plain text"
    local result = select.find_backward(text, 10)
    assert.is_nil(result)
  end)
end)

--------------------------------------------------------------------------------
-- find_forward
--------------------------------------------------------------------------------
describe("find_forward", function()
  it("finds closing bracket for a simple widget", function()
    local text = "Text('hello')"
    local result = select.find_forward(text, 6) -- start after '('
    assert.is_not_nil(result)
    assert.are.equal(13, result.bracket_pos) -- ')' at end
  end)

  it("skips nested bracket pairs", function()
    local text = "Scaffold(body: Text('hi'))"
    local result = select.find_forward(text, 10) -- start after Scaffold's '('
    assert.is_not_nil(result)
    assert.are.equal(26, result.bracket_pos) -- outer ')'
  end)

  it("returns nil when no closing bracket is found", function()
    local text = "Text("
    local result = select.find_forward(text, 6)
    assert.is_nil(result)
  end)
end)

--------------------------------------------------------------------------------
-- find_widget_range: cursor on widget name (Strategy 1)
--------------------------------------------------------------------------------
describe("find_widget_range - cursor on widget name", function()
  it("selects a simple widget when cursor is on its name", function()
    local text = "Text('hello')"
    local range = select.find_widget_range(text, offset_of(text, "Text"))
    assert.are.equal("Text('hello')", selected(text, range))
  end)

  it("selects a nested widget when cursor is on its name", function()
    local text = "Scaffold(body: Text('hi'))"
    local range = select.find_widget_range(text, offset_of(text, "Text"))
    assert.are.equal("Text('hi')", selected(text, range))
  end)

  it("selects Scaffold including its entire subtree", function()
    local text = "Scaffold(body: Text('hi'))"
    local range = select.find_widget_range(text, offset_of(text, "Scaffold"))
    assert.are.equal("Scaffold(body: Text('hi'))", selected(text, range))
  end)

  it("selects a widget with generic type parameters", function()
    local text = "ListView<String>(children: [])"
    local range = select.find_widget_range(text, offset_of(text, "ListView"))
    assert.are.equal("ListView<String>(children: [])", selected(text, range))
  end)

  it("selects a named constructor", function()
    local text = "Text.rich(TextSpan())"
    local range = select.find_widget_range(text, offset_of(text, "Text"))
    assert.are.equal("Text.rich(TextSpan())", selected(text, range))
  end)

  it("excludes the const keyword", function()
    local text = "const Text('hello')"
    local range = select.find_widget_range(text, offset_of(text, "Text"))
    assert.are.equal("Text('hello')", selected(text, range))
  end)

  it("selects multiline widget from name", function()
    local text = make_text([[
Scaffold(
  appBar: AppBar(
    title: Text('Hello'),
  ),
  body: Column(),
)]])
    local range = select.find_widget_range(text, offset_of(text, "Scaffold"))
    assert.are.equal(text, selected(text, range))
  end)
end)

--------------------------------------------------------------------------------
-- find_widget_range: cursor inside widget body (Strategy 2)
--------------------------------------------------------------------------------
describe("find_widget_range - cursor inside widget body", function()
  it("selects the enclosing widget when cursor is on a property name", function()
    local text = "Scaffold(body: Text('hi'))"
    -- cursor on 'b' of 'body'
    local range = select.find_widget_range(text, offset_of(text, "body"))
    assert.are.equal("Scaffold(body: Text('hi'))", selected(text, range))
  end)

  it("selects inner widget when cursor is inside its parens", function()
    local text = "Scaffold(body: Text('hello world'))"
    -- cursor on 'w' of 'world', inside Text's parens
    local range = select.find_widget_range(text, offset_of(text, "world"))
    assert.are.equal("Text('hello world')", selected(text, range))
  end)

  it("selects enclosing widget in a multiline tree", function()
    local text = make_text([[
MaterialApp(
  child: Scaffold(
    appBar: AppBar(
      title: Text('Hello'),
    ),
    body: Column(
      children: [
        Container(
          child: Text('World'),
        ),
        ListView(),
      ],
    ),
  ),
)]])
    -- cursor on "appBar:" which is inside Scaffold's parens
    local range = select.find_widget_range(text, offset_of(text, "appBar"))
    local result = selected(text, range)
    -- Should select Scaffold(...) since appBar: is a property of Scaffold
    assert.truthy(result:match("^Scaffold%("))
    assert.truthy(result:match("%)$"))
  end)
end)

--------------------------------------------------------------------------------
-- find_widget_range: full widget tree scenario (from the spec)
--------------------------------------------------------------------------------
describe("find_widget_range - full Flutter widget tree", function()
  local text = make_text([[
MaterialApp(
  child: Scaffold(
    appBar: AppBar(
      title: Text('Hello'),
    ),
    body: Column(
      children: [
        Container(
          child: Text('World'),
        ),
        ListView(),
      ],
    ),
  ),
)]])

  it("selects Scaffold and all descendants when cursor is on Scaffold", function()
    local range = select.find_widget_range(text, offset_of(text, "Scaffold"))
    local result = selected(text, range)
    assert.truthy(result:match("^Scaffold%("))
    assert.truthy(result:match("AppBar"))
    assert.truthy(result:match("Column"))
    assert.truthy(result:match("Container"))
    assert.truthy(result:match("ListView"))
    assert.truthy(result:match("%)$"))
  end)

  it("selects Container and its child Text when cursor is on Container", function()
    local range = select.find_widget_range(text, offset_of(text, "Container"))
    local result = selected(text, range)
    assert.truthy(result:match("^Container%("))
    assert.truthy(result:match("Text%('World'%)"))
    assert.truthy(result:match("%)$"))
    -- Should NOT include ListView
    assert.is_falsy(result:match("ListView"))
  end)

  it("selects AppBar and its child Text when cursor is on AppBar", function()
    local range = select.find_widget_range(text, offset_of(text, "AppBar"))
    local result = selected(text, range)
    assert.truthy(result:match("^AppBar%("))
    assert.truthy(result:match("Text%('Hello'%)"))
    assert.truthy(result:match("%)$"))
  end)

  it("selects Column and all children when cursor is on Column", function()
    local range = select.find_widget_range(text, offset_of(text, "Column"))
    local result = selected(text, range)
    assert.truthy(result:match("^Column%("))
    assert.truthy(result:match("Container"))
    assert.truthy(result:match("ListView"))
    assert.truthy(result:match("%)$"))
  end)

  it("selects only Text('Hello') when cursor is on the first Text", function()
    -- Find the first 'Text' which is after 'title: '
    local title_pos = text:find("title: Text")
    local text_pos = text:find("Text", title_pos)
    local range = select.find_widget_range(text, text_pos)
    local result = selected(text, range)
    assert.are.equal("Text('Hello')", result)
  end)

  it("selects MaterialApp and everything when cursor is on MaterialApp", function()
    local range = select.find_widget_range(text, offset_of(text, "MaterialApp"))
    local result = selected(text, range)
    assert.are.equal(text, result)
  end)

  it("selects ListView() when cursor is on ListView", function()
    local range = select.find_widget_range(text, offset_of(text, "ListView"))
    local result = selected(text, range)
    assert.are.equal("ListView()", result)
  end)
end)

--------------------------------------------------------------------------------
-- find_widget_range: edge cases
--------------------------------------------------------------------------------
describe("find_widget_range - edge cases", function()
  it("returns nil for empty text", function()
    assert.is_nil(select.find_widget_range("", 1))
  end)

  it("returns nil for offset out of range", function()
    assert.is_nil(select.find_widget_range("Text()", 0))
    assert.is_nil(select.find_widget_range("Text()", 100))
  end)

  it("returns nil for plain text with no brackets", function()
    assert.is_nil(select.find_widget_range("just some text", 5))
  end)

  it("handles cursor at the very start of a widget name", function()
    local text = "Text('hello')"
    local range = select.find_widget_range(text, 1)
    assert.are.equal("Text('hello')", selected(text, range))
  end)

  it("handles cursor at the very end of a widget name", function()
    local text = "Text('hello')"
    -- 't' of Text is at position 4
    local range = select.find_widget_range(text, 4)
    assert.are.equal("Text('hello')", selected(text, range))
  end)

  it("handles widget with no arguments", function()
    local text = "Divider()"
    local range = select.find_widget_range(text, 1)
    assert.are.equal("Divider()", selected(text, range))
  end)

  it("handles multiple widgets at the same level", function()
    local text = make_text([[
Column(
  children: [
    Text('A'),
    Text('B'),
  ],
)]])
    -- Find second Text
    local first_text_end = text:find("Text%('A'%)")
    local second_text_pos = text:find("Text", first_text_end + 10)
    local range = select.find_widget_range(text, second_text_pos)
    assert.are.equal("Text('B')", selected(text, range))
  end)

  it("handles deeply nested widgets", function()
    local text = "A(B(C(D(E()))))"
    local range = select.find_widget_range(text, offset_of(text, "D"))
    assert.are.equal("D(E())", selected(text, range))
  end)

  it("returns nil when cursor is on the outermost closing paren", function()
    local text = "Scaffold(body: Text('hi'))"
    -- cursor on the last ')' at position 26 -- all brackets are balanced
    local range = select.find_widget_range(text, #text)
    assert.is_nil(range)
  end)

  it("selects enclosing widget when cursor is just before closing paren", function()
    local text = "Scaffold(body: Text('hi'))"
    -- cursor one position before the last ')' (on the inner ')')
    local range = select.find_widget_range(text, #text - 1)
    assert.is_not_nil(range)
    local result = selected(text, range)
    assert.truthy(result:match("^Scaffold%("))
  end)

  it("handles widget preceded by 'new' keyword", function()
    local text = "new Text('hello')"
    local range = select.find_widget_range(text, offset_of(text, "Text"))
    assert.are.equal("Text('hello')", selected(text, range))
  end)

  it("handles widget preceded by assignment", function()
    local text = "var w = Text('hello');"
    local range = select.find_widget_range(text, offset_of(text, "Text"))
    assert.are.equal("Text('hello')", selected(text, range))
  end)

  it("handles widget preceded by return statement", function()
    local text = "return Scaffold(body: Text('hi'));"
    local range = select.find_widget_range(text, offset_of(text, "Scaffold"))
    assert.are.equal("Scaffold(body: Text('hi'))", selected(text, range))
  end)
end)
