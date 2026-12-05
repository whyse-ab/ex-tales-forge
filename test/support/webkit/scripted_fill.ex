defmodule TalesForge.Webkit.ScriptedFill do
  @moduledoc """
  The fill on Begin for the WebKit check (`test/webkit/README.md`): no model
  and no network. Each call waits `WEBKIT_FILL_DELAY_MS` (default 1500), so the
  browser can see the busy button, then fills the pronouns, look and carry. While
  the file named by config `:webkit_fill_fail_file` exists it fails like a
  provider error (status 503), so the check can show the defaults and the note.
  """
  @behaviour TalesForge.CharacterCreation.Fill.Adapter

  @impl true
  def fill(_request, _opts) do
    Process.sleep(String.to_integer(System.get_env("WEBKIT_FILL_DELAY_MS", "1500")))

    if File.exists?(Application.get_env(:ex_tales_forge, :webkit_fill_fail_file, "")) do
      {:error, {:api_error, 503, "scripted failure"}}
    else
      {:ok,
       %{
         "pronouns" => "they/them",
         "appearance" => "Slight and quick, in a coat patched at both elbows.",
         "personality" => "Easy in company, and quicker to joke than to explain."
       }}
    end
  end
end
