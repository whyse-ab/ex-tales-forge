defmodule TalesForgeWeb.ErrorHTML do
  @moduledoc """
  HTML errors. 404 and 500 use `TalesForgeWeb.ErrorPages` (the manuscript
  skin). JSON and unknown formats stay plain (`TalesForgeWeb.ErrorJSON`, and
  the catch-all in `ErrorPages`).
  """
  defdelegate render(template, assigns), to: TalesForgeWeb.ErrorPages
end
