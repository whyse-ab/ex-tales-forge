defmodule TalesForge.Game.CharacterVoice.MindStep.GutReason do
  @moduledoc """
  Runs the guarded gut-reaction Jev call and returns `{tag, nil}` or
  `{nil, fallback_reason}` from one call (#1238, decision 0116).
  """

  alias TalesForge.AI.Jev
  alias TalesForge.Characters

  @default_timeout_ms 1500

  @doc """
  Resolves `{tag, nil}` or `{nil, reason}` for the text that `build_text`
  returns and `questions`. `build_text` runs only after `INTENT_JEV` is on,
  Jev is configured and the gate allows the call.
  """
  @spec resolve((-> String.t()), keyword(), Ecto.UUID.t()) ::
          {String.t() | nil, String.t() | nil}
  def resolve(build_text, questions, session_id) when is_function(build_text, 0) do
    cond do
      Application.get_env(:ex_tales_forge, :intent_jev, :off) != :on ->
        {nil, "INTENT_JEV off"}

      not Jev.configured?() ->
        {nil, "Jev not configured"}

      true ->
        checked_call(build_text, questions, session_id)
    end
  rescue
    _exception -> {nil, "error"}
  catch
    _kind, _reason -> {nil, "error"}
  end

  defp checked_call(build_text, questions, session_id) do
    case Jev.check("gut_reaction") do
      :ok -> call_jev(build_text.(), questions, session_id)
      {:error, reason} -> {nil, "gate refused (#{reason})"}
    end
  end

  defp call_jev(text, questions, session_id) do
    opts = [purpose: "gut_reaction", session_id: session_id, receive_timeout: timeout_ms()]

    case Jev.pick_result(text, questions, opts) do
      {:ok, %{gut: gut}} when is_binary(gut) -> validate_tag(gut)
      {:ok, _none} -> {nil, "none"}
      :none -> {nil, "none"}
      {:error, reason} -> {nil, format_error(reason)}
    end
  end

  defp validate_tag(tag) do
    if tag in Characters.mind_tags(),
      do: {tag, nil},
      else: {nil, "outside tag set (#{tag})"}
  end

  defp format_error(%{reason: :timeout}), do: "timeout"
  defp format_error(%{status: status}) when is_integer(status), do: "error (HTTP #{status})"
  defp format_error(_other), do: "error"

  defp timeout_ms,
    do: Application.get_env(:ex_tales_forge, :intent_jev_timeout_ms, @default_timeout_ms)
end
