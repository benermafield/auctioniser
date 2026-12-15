import { describe, expect, it } from 'vitest';
import { LuaParseError, parseLuaValue, parseSavedVariables } from './luaParser';

describe('parseLuaValue', () => {
  it('parses scalars', () => {
    expect(parseLuaValue('42')).toBe(42);
    expect(parseLuaValue('-3.5')).toBe(-3.5);
    expect(parseLuaValue('1e+15')).toBe(1e15);
    expect(parseLuaValue('0x1F')).toBe(31);
    expect(parseLuaValue('true')).toBe(true);
    expect(parseLuaValue('false')).toBe(false);
    expect(parseLuaValue('nil')).toBe(null);
  });

  it('parses strings with escapes', () => {
    expect(parseLuaValue('"a\\"b\\\\c\\nd"')).toBe('a"b\\c\nd');
    expect(parseLuaValue("'it''s'".replace("''", "\\'"))).toBe("it's");
    expect(parseLuaValue('"\\124cffffffff"')).toBe('|cffffffff');
    expect(parseLuaValue('[[long\nstring]]')).toBe('long\nstring');
    expect(parseLuaValue('[==[a]]b]==]')).toBe('a]]b');
  });

  it('turns sequences into arrays and keyed tables into objects', () => {
    expect(parseLuaValue('{ 1, 2, 3 }')).toEqual([1, 2, 3]);
    expect(parseLuaValue('{ [1] = "a", [2] = "b" }')).toEqual(['a', 'b']);
    expect(parseLuaValue('{ ["x"] = 1, y = 2 }')).toEqual({ x: 1, y: 2 });
    expect(parseLuaValue('{ [2] = "b", [5] = "e" }')).toEqual({ '2': 'b', '5': 'e' });
    expect(parseLuaValue('{}')).toEqual({});
  });

  it('drops nil entries like Lua does', () => {
    expect(parseLuaValue('{ a = nil, b = 1 }')).toEqual({ b: 1 });
  });

  it('handles WoW-style array comments and trailing separators', () => {
    const src = `{
      {
        ["itemKey"] = "2589",
      }, -- [1]
      {
        ["itemKey"] = "14047",
      }; -- [2]
    }`;
    expect(parseLuaValue(src)).toEqual([{ itemKey: '2589' }, { itemKey: '14047' }]);
  });

  it('reports the position of errors', () => {
    try {
      parseLuaValue('{\n  ["a"] = 1\n  ["b"] = 2\n}');
      expect.unreachable();
    } catch (e) {
      expect(e).toBeInstanceOf(LuaParseError);
      expect((e as LuaParseError).line).toBe(3);
    }
  });

  it('rejects code that is not data', () => {
    expect(() => parseLuaValue('os.exit()')).toThrow(LuaParseError);
    expect(() => parseLuaValue('function() end')).toThrow(LuaParseError);
  });
});

describe('parseSavedVariables', () => {
  it('parses several top-level assignments, comments and a BOM', () => {
    const src = '﻿-- header comment\n--[[ block\ncomment ]]\nFoo = {\n\t["a"] = 1,\n}\nBar = "x"\n';
    expect(parseSavedVariables(src)).toEqual({ Foo: { a: 1 }, Bar: 'x' });
  });

  it('accepts an empty file', () => {
    expect(parseSavedVariables('\n')).toEqual({});
  });
});
