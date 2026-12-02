defmodule PlausibleWeb.EconomicsControllerTest do
  use PlausibleWeb.ConnCase, async: false
  alias Plausible.Economics

  setup [:create_user, :log_in]

  setup %{user: user} do
    site = insert(:site, domain: "economics.example", members: [user])
    Application.put_env(:plausible, Plausible.Economics, plug: {Req.Test, __MODULE__})
    on_exit(fn -> Application.delete_env(:plausible, Plausible.Economics) end)
    %{site: site}
  end

  @report %{
    "generatedAt" => "2026-11-09T10:00:00Z",
    "days" => 56,
    "cohortDays" => 30,
    "notes" => ["Free cost: model calls."],
    "daily" => [
      %{
        "day" => "2026-11-08",
        "signups" => 108,
        "freeUsd" => 18.12,
        "paidUsd" => 25.64,
        "orders" => 6,
        "firstOrders" => 2,
        "revenue" => 136
      }
    ],
    "weeks" => [
      %{
        "key" => "2026-10-05",
        "signups" => 40,
        "buyers" => 2,
        "freeUsd" => 10.0,
        "revenue" => 50.0,
        "payback" => 5.0,
        "age" => 30,
        "freePerSignup" => 0.25
      }
    ],
    "sources" => [
      %{
        "key" => "(before tracking)",
        "signups" => 3,
        "buyers" => 0,
        "freeUsd" => 0,
        "revenue" => 0,
        "payback" => nil,
        "freePerSignup" => 0
      },
      %{
        "key" => "(direct or unknown)",
        "signups" => 3,
        "buyers" => 0,
        "freeUsd" => 0,
        "revenue" => 0,
        "payback" => nil,
        "freePerSignup" => 0
      },
      %{
        "key" => "email",
        "signups" => 3,
        "buyers" => 0,
        "freeUsd" => 0,
        "revenue" => 0,
        "payback" => nil,
        "freePerSignup" => 0
      },
      %{
        "key" => "google",
        "signups" => 3,
        "buyers" => 0,
        "freeUsd" => 0,
        "revenue" => 0,
        "payback" => nil,
        "freePerSignup" => 0
      },
      %{
        "key" => "search.brave.com",
        "signups" => 3,
        "buyers" => 0,
        "freeUsd" => 0,
        "revenue" => 0,
        "payback" => nil,
        "freePerSignup" => 0
      },
      %{
        "key" => "newref",
        "signups" => 3,
        "buyers" => 0,
        "freeUsd" => 0,
        "revenue" => 0,
        "payback" => nil,
        "freePerSignup" => 0
      },
      %{
        "key" => "sunodownloader",
        "signups" => 55,
        "buyers" => 0,
        "freeUsd" => 18.27,
        "revenue" => 0,
        "payback" => 0.0,
        "freePerSignup" => 0.332
      }
    ]
  }

  test "empty state links to the endpoint form", %{conn: conn} do
    assert get(conn, "/economics.example/economics") |> html_response(200) =~
             "Connect a cost report"

    assert get(conn, "/economics.example/economics/settings") |> html_response(200) =~
             "Bearer token"
  end

  test "renders the report and sends the token, never shows it", %{conn: conn, site: site} do
    {:ok, _} =
      Economics.save_source(site.id, %{
        "url" => "https://app.example/api/ops/economics",
        "token" => "never-render-this-token"
      })

    Req.Test.stub(__MODULE__, fn conn ->
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer never-render-this-token"]
      assert %{"days" => "90", "format" => "2"} = Plug.Conn.Query.decode(conn.query_string)
      Req.Test.json(conn, @report)
    end)

    html = get(conn, "/economics.example/economics?days=90") |> html_response(200)
    assert html =~ "sunodownloader"
    assert html =~ "/favicon/sources/sunodownloader.io"
    assert html =~ "/favicon/sources/search.brave.com"
    assert html =~ "Before source tracking"
    assert html =~ "newref"
    assert html =~ "$18.27"
    assert html =~ "5.0×"
    assert html =~ "last 56 UTC days"
    assert html =~ "Last 90 Days"
    refute html =~ "Custom Range"
    refute html =~ "period=last_month"
    refute html =~ "never-render-this-token"

    settings = get(conn, "/economics.example/economics/settings") |> html_response(200)
    refute settings =~ "never-render-this-token"
  end

  test "a raw export is computed in UTC days, times shown in the site's timezone", %{
    conn: conn,
    site: site
  } do
    site =
      site |> Ecto.Changeset.change(timezone: "Australia/Melbourne") |> Plausible.Repo.update!()

    {:ok, _} = Economics.save_source(site.id, %{"url" => "https://app.example/x", "token" => "t"})
    now = System.os_time(:second)
    today = Date.utc_today() |> Date.to_iso8601()
    midnight = div(now, 86_400) * 86_400

    Req.Test.stub(__MODULE__, fn conn ->
      params = Plug.Conn.Query.decode(conn.query_string)
      assert params["days"] == "7"

      # The longest window the page offers, so every period comes from one (cached) export.
      assert String.to_integer(params["since"]) ==
               Plausible.Economics.Report.since("Etc/UTC", 180)

      Req.Test.json(conn, %{
        "format" => 2,
        "generatedAt" => "2026-11-10T10:00:00Z",
        "notes" => ["Free cost: model calls."],
        "users" => [%{"id" => "u1", "at" => now - 60, "source" => "taaft"}],
        "costs" => [
          %{"user" => "u1", "at" => now, "kind" => "Video", "free" => 0.42, "paid" => 0}
        ],
        "orders" => [],
        "payers" => [
          %{
            "id" => "p1",
            "email" => "buyer@example.com",
            "at" => now - 86_400 * 3,
            "source" => "google",
            "platform" => "ios",
            "billingCountry" => "DE",
            "orders" => 2,
            "usd" => 31,
            "refunds" => 0,
            "firstPaidAt" => now - 86_400,
            "lastPaidAt" => now - 3600,
            "plan" => "creator_monthly",
            "credits" => %{"bought" => 480, "granted" => 15, "used" => 123, "left" => 372},
            "costUsd" => 40.5,
            "lastActiveAt" => now - 60
          }
        ],
        "freeQuotas" => %{
          "quotas" => [
            %{"key" => "video", "label" => "MV previews", "unit" => "usd", "limit" => 25},
            %{"key" => "analysis", "label" => "Analyses", "unit" => "count", "limit" => 150}
          ],
          "days" => [
            %{"day" => today, "key" => "video", "used" => 25.3, "fullAt" => midnight + 3600 * 3},
            %{"day" => today, "key" => "analysis", "used" => 30, "fullAt" => nil},
            %{
              "day" => Date.utc_today() |> Date.add(-1) |> Date.to_iso8601(),
              "key" => "video",
              "used" => 25,
              "fullAt" => midnight - 3600
            }
          ]
        }
      })
    end)

    html = get(conn, "/economics.example/economics?period=7d") |> html_response(200)
    assert html =~ ~s(data-economics-section="quotas")
    assert html =~ ~s(data-economics-section="usage")
    assert html =~ "Spent on"
    assert html =~ "1 account · $0.42 each"
    assert html =~ "1 sign-up · 0 orders"
    assert html =~ "Last 7 Days"
    assert html =~ "Custom Range"
    assert html =~ "period=last_month"

    full_at =
      (midnight + 3600 * 3)
      |> DateTime.from_unix!()
      |> DateTime.shift_zone!("Australia/Melbourne")
      |> Calendar.strftime("%H:%M")

    assert html =~ "Full at #{full_at} · waits for the reset"
    assert html =~ "Melbourne time (00:00 UTC)"
    assert html =~ "Also full yesterday"
    assert html =~ "Not full yesterday"
    refute html =~ ~s(data-economics-section="daily")
    assert html =~ ~s(data-economics-section="payers" data-collapsed-default="true")
    assert html =~ ~s(data-economics-section="summary" data-collapsed-default="false")
    assert html =~ "120 left · 20% used"
    assert html =~ ~s(data-economics-section="payers")
    assert html =~ "buyer@example.com"
    assert html =~ "Germany"
    assert html =~ "Creator monthly · iOS"
    assert html =~ "372"
    assert html =~ "-$9.50"
    assert html =~ ~s(data-payer-row data-source="google")
    assert html =~ "data-payer-pager"
    start = PlausibleWeb.EconomicsView.utc_day_start("Australia/Melbourne")
    assert html =~ "(UTC days) · a day starts at #{start} Melbourne time"
    assert html =~ "There&#39;s An AI For That"
    assert html =~ "$0.42"
    assert html =~ "so far"

    # Another period is computed from the kept export: the app is not asked again.
    Req.Test.stub(__MODULE__, fn _ -> flunk("the export should come from memory") end)
    html = get(conn, "/economics.example/economics?period=yesterday") |> html_response(200)
    assert html =~ "No model cost"

    # Refresh asks the app again and goes back to the same period.
    test = self()

    Req.Test.stub(__MODULE__, fn conn ->
      send(test, :asked)
      Req.Test.json(conn, %{"users" => [], "costs" => [], "orders" => []})
    end)

    conn = get(conn, "/economics.example/economics?period=yesterday&refresh=1")
    assert redirected_to(conn) == "/economics.example/economics?period=yesterday"
    assert_received :asked
  end

  test "a refused token shows an error", %{conn: conn, site: site} do
    {:ok, _} = Economics.save_source(site.id, %{"url" => "https://app.example/x", "token" => "t"})
    Req.Test.stub(__MODULE__, fn conn -> Plug.Conn.send_resp(conn, 403, "Forbidden") end)
    assert get(conn, "/economics.example/economics") |> html_response(200) =~ "refused the token"
  end

  test "saving requires https and keeps the token when blank", %{conn: conn, site: site} do
    conn1 =
      post(conn, "/economics.example/economics/settings", %{
        "source" => %{"url" => "http://app.example/x", "token" => "t"}
      })

    assert html_response(conn1, 422) =~ "https://"

    post(conn, "/economics.example/economics/settings", %{
      "source" => %{"url" => "https://app.example/x", "token" => "first"}
    })

    post(conn, "/economics.example/economics/settings", %{
      "source" => %{"url" => "https://app.example/y", "token" => ""}
    })

    conn2 =
      post(conn, "/economics.example/economics/settings", %{"source" => %{"url" => "   "}})

    assert html_response(conn2, 422) =~ "blank"

    Req.Test.stub(__MODULE__, fn conn ->
      assert %{"days" => "30"} = Plug.Conn.Query.decode(conn.query_string)
      Req.Test.json(conn, @report)
    end)

    assert get(conn, "/economics.example/economics?days[]=1") |> html_response(200)

    source = Economics.source(site.id)
    assert source.url == "https://app.example/y"
    assert source.token == "first"
  end

  test "nonmembers cannot open it", %{conn: conn} do
    other = insert(:site, domain: "other-economics.example", public: true)
    assert get(conn, "/#{other.domain}/economics") |> html_response(404)
    assert get(conn, "/#{other.domain}/economics/settings") |> html_response(404)
  end
end
