defmodule TalesForge.AI.ImageTest do
  use ExUnit.Case, async: true

  alias TalesForge.AI.Image

  @png <<0x89, "PNG", 13, 10, 26, 10, "data">>

  defp stub(fun), do: Req.Test.stub(TalesForge.AI.Image.XAI, fun)

  defp reply(conn, status, body), do: Req.Test.json(Plug.Conn.put_status(conn, status), body)

  defp b64_ok(conn), do: reply(conn, 200, %{"data" => [%{"b64_json" => Base.encode64(@png)}]})

  defp capture do
    test = self()

    stub(fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      send(
        test,
        {:req, conn.request_path, Plug.Conn.get_req_header(conn, "authorization"),
         Jason.decode!(body)}
      )

      b64_ok(conn)
    end)
  end

  test "a prompt with no reference goes to generations, with the bearer key" do
    capture()

    assert {:ok, %{bytes: @png, mime: "image/png", elapsed_ms: ms}} =
             Image.generate("a sheet", api_key: "k", aspect_ratio: "16:9")

    assert is_integer(ms) and ms >= 0
    assert_received {:req, "/v1/images/generations", ["Bearer k"], body}

    assert %{"prompt" => "a sheet", "aspect_ratio" => "16:9", "model" => "grok-imagine-image"} =
             body

    refute Map.has_key?(body, "image")
  end

  test "one reference goes to edits as a data URI" do
    capture()
    assert {:ok, _} = Image.generate("a scene", api_key: "k", references: [@png])

    assert_received {:req, "/v1/images/edits", _,
                     %{"image" => %{"type" => "image_url", "url" => url}}}

    assert url == "data:image/png;base64," <> Base.encode64(@png)
  end

  @tag :tmp_dir
  test "more references go to edits as a list, and a path is read", %{tmp_dir: dir} do
    path = Path.join(dir, "sheet.png")
    File.write!(path, @png)
    capture()
    assert {:ok, _} = Image.generate("a scene", api_key: "k", references: [path, @png])
    assert_received {:req, "/v1/images/edits", _, %{"images" => [_, _]}}
  end

  test "a missing reference file is an error" do
    assert {:error, {:reference_not_found, "nope.png"}} =
             Image.generate("x", api_key: "k", references: ["nope.png"])
  end

  test "a blank XAI_API_KEY is an error before any call" do
    stub(fn _conn -> flunk("no call expected") end)
    assert {:error, :missing_xai_api_key} = Image.generate("x", api_key: "")
  end

  test "an HTTP error gives the status and body" do
    stub(&reply(&1, 429, %{"error" => "slow down"}))

    assert {:error, {:api_error, 429, %{"error" => "slow down"}}} =
             Image.generate("x", api_key: "k")
  end

  test "a URL response is downloaded" do
    stub(fn
      %{request_path: "/v1/images/generations"} = conn ->
        reply(conn, 200, %{"data" => [%{"url" => "https://imgs.test/out.png"}]})

      %{request_path: "/out.png"} = conn ->
        Plug.Conn.send_resp(conn, 200, @png)
    end)

    assert {:ok, %{bytes: @png, mime: "image/png"}} = Image.generate("x", api_key: "k")
  end
end
