defmodule Plausible.Economics.PeriodTest do
  use ExUnit.Case, async: true
  alias Plausible.Economics.Period

  @today ~D[2026-12-02]

  test "presets are UTC days, as the dashboard names them" do
    assert %{key: "30d", label: "Last 30 Days", from: ~D[2026-11-03], to: @today} =
             Period.resolve(%{}, @today)

    assert %{from: @today, to: @today} = Period.resolve(%{"period" => "today"}, @today)

    assert %{label: "Yesterday", from: ~D[2026-12-01], to: ~D[2026-12-01]} =
             Period.resolve(%{"period" => "yesterday"}, @today)

    assert %{from: ~D[2026-12-01], to: @today} = Period.resolve(%{"period" => "month"}, @today)

    assert %{label: "Last Month", from: ~D[2026-11-01], to: ~D[2026-11-30]} =
             Period.resolve(%{"period" => "last_month"}, @today)

    assert %{from: ~D[2026-06-06], first: ~D[2026-06-06]} =
             Period.resolve(%{"period" => "180d"}, @today)
  end

  test "a custom range is ordered and kept inside what the apps export" do
    assert %{key: "custom", label: "Nov 3 – Nov 20", from: ~D[2026-11-03], to: ~D[2026-11-20]} =
             Period.resolve(
               %{"period" => "custom", "from" => "2026-11-20", "to" => "2026-11-03"},
               @today
             )

    assert %{from: ~D[2026-06-06], to: @today} =
             Period.resolve(%{"from" => "2025-01-01", "to" => "2027-01-01"}, @today)

    assert %{key: "custom", label: "Nov 9"} =
             Period.resolve(%{"from" => "2026-11-09", "to" => "2026-11-09"}, @today)
  end

  test "the older days=N still works; anything else is the default" do
    assert %{key: "7d", from: ~D[2026-11-26]} = Period.resolve(%{"days" => "7"}, @today)
    assert %{key: "custom", from: ~D[2026-11-05]} = Period.resolve(%{"days" => "28"}, @today)
    assert %{key: "30d"} = Period.resolve(%{"days" => ["1"]}, @today)

    assert %{key: "30d"} =
             Period.resolve(%{"period" => "nope", "from" => "x", "to" => "y"}, @today)
  end
end
