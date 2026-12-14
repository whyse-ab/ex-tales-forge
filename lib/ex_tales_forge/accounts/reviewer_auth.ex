defmodule TalesForge.Accounts.ReviewerAuth do
  @moduledoc """
  The reviewer access code: one shared code for reviewers who have no X or
  GitHub account. The login is on while REVIEWER_ACCESS_CODE is at least
  20 characters and today (UTC) is on or before REVIEWER_UNTIL (an ISO
  date). An unset, short or invalid date turns the login off. When the
  login is off, every reviewer session ends at its next request
  (`TalesForge.Accounts.PlayerAuth.viewer/1`).
  """

  @min_code_length 20

  @doc "True while the code is at least #{@min_code_length} characters and the end date has not passed."
  @spec enabled?(Date.t()) :: boolean()
  def enabled?(today \\ Date.utc_today()) do
    config = Application.get_env(:ex_tales_forge, :reviewer_access, [])
    present?(config[:code]) and on_or_before?(today, config[:until])
  end

  @doc "`:ok` for the right code while the login is on. A wrong code waits a moment first."
  @spec check_code(term()) :: :ok | :error
  def check_code(code) do
    expected = Application.get_env(:ex_tales_forge, :reviewer_access, [])[:code]

    if is_binary(code) and enabled?() and Plug.Crypto.secure_compare(code, expected) do
      :ok
    else
      Process.sleep(Application.get_env(:ex_tales_forge, :reviewer_failure_delay_ms, 1_000))
      :error
    end
  end

  defp present?(value),
    do: is_binary(value) and String.length(String.trim(value)) >= @min_code_length

  defp on_or_before?(today, until) when is_binary(until) do
    case Date.from_iso8601(String.trim(until)) do
      {:ok, last_day} -> Date.compare(today, last_day) != :gt
      {:error, _} -> false
    end
  end

  defp on_or_before?(_today, _until), do: false
end

defmodule TalesForge.Accounts.ReviewerAuth.Boot do
  @moduledoc false

  require Logger

  alias TalesForge.Accounts.ReviewerAuth
  alias TalesForge.Turn.Tales.Viewer

  @min_code_length 20
  @session_key "reviewer"

  @spec session_key() :: String.t()
  def session_key, do: @session_key

  @spec accept_code(term()) :: {:ok, String.t()} | :blank | :too_short
  def accept_code(code) when is_binary(code) do
    trimmed = String.trim(code)

    cond do
      trimmed == "" -> :blank
      String.length(trimmed) < @min_code_length -> :too_short
      true -> {:ok, trimmed}
    end
  end

  def accept_code(_code), do: :blank

  @spec log_setup(term()) :: :ok
  def log_setup(raw \\ System.get_env("REVIEWER_ACCESS_CODE")) do
    if accept_code(raw) == :too_short do
      Logger.warning(
        "REVIEWER_ACCESS_CODE is shorter than #{@min_code_length} characters; the reviewer login stays off."
      )
    end

    :ok
  end

  @spec new_owner() :: String.t()
  def new_owner,
    do: "reviewer:" <> Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)

  @spec owner?(term()) :: boolean()
  def owner?("reviewer:" <> rest), do: rest != ""
  def owner?(_value), do: false

  @spec viewer(map()) :: Viewer.t() | nil
  def viewer(%{@session_key => owner}) do
    if owner?(owner) and ReviewerAuth.enabled?() do
      %Viewer{owner: owner, team?: false, label: "Reviewer"}
    end
  end

  def viewer(_session), do: nil
end
