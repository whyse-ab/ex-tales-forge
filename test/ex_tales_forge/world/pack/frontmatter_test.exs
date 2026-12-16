defmodule TalesForge.World.Pack.FrontmatterTest do
  use ExUnit.Case, async: true

  alias TalesForge.World.Pack.Frontmatter

  describe "parse/1" do
    test "reads scalars, inline lists and block lists, then trims the body" do
      content = """
      ---
      # a comment
      name: Tin Valley
      colons: A, plain: value
      count: 3
      negative: -2
      on: TRUE
      off: false
      tags: [a, b,  c ,]
      lines:
        - one
        - 4
      after: still here
      ---

      Body text.
      """

      assert {fm, "Body text."} = Frontmatter.parse(content)

      assert fm == %{
               "name" => "Tin Valley",
               "colons" => "A, plain: value",
               "count" => 3,
               "negative" => -2,
               "on" => true,
               "off" => false,
               "tags" => ["a", "b", "c"],
               "lines" => ["one", 4],
               "after" => "still here"
             }
    end

    test "a scalar line closes a block list, and a stray line is skipped" do
      assert {%{"a" => ["x"], "b" => 1, "c" => 2}, ""} =
               Frontmatter.parse(
                 "---\na:\n- x\nb: 1\nnot a key value line\n- ignored\nc: 2\n---\n"
               )
    end

    test "a file without a frontmatter block is all body" do
      assert Frontmatter.parse("\n# Title\n\ntext\n") == {%{}, "# Title\n\ntext"}
    end
  end

  test "read!/1 reads a shipped pack file" do
    path = Path.join(:code.priv_dir(:ex_tales_forge), "adventures/tin_valley/adventure.md")

    assert {%{
              "adventure_id" => "tin_valley",
              "situation_lines" => [_],
              "title" => "Swords of Tin Valley"
            }, "# Tin Valley" <> _} = Frontmatter.read!(path)
  end
end
