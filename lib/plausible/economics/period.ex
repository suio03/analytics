defmodule Plausible.Economics.Period do
  @moduledoc """
  The period the Economics page shows, from its query string: the dashboard's presets, or any two
  dates. Days are UTC ones (the days the apps reset their free quotas on) and reach back at most
  #{180} days, which is what the apps export.
  """

  @max_days 180
  @default "30d"

  # Grouped as the menu shows them.
  @presets [
    [{"today", "Today"}, {"yesterday", "Yesterday"}],
    [{"7d", "Last 7 Days"}, {"30d", "Last 30 Days"}],
    [{"month", "Month to Date"}, {"last_month", "Last Month"}],
    [{"90d", "Last 90 Days"}, {"180d", "Last 180 Days"}]
  ]
  @labels @presets |> List.flatten() |> Map.new()

  def max_days, do: @max_days
  def presets, do: @presets

  @doc """
  `%{key, label, from, to, first}` for the page's params: `period` (a preset key, or `custom` with
  `from` and `to` ISO dates) or the older `days=N`. Anything else is the default, Last 30 Days.
  `first` is the earliest day a period can start on.
  """
  def resolve(params, today \\ Date.utc_today()) do
    first = Date.add(today, 1 - @max_days)

    {key, from, to} =
      with nil <- preset(params["period"], today),
           nil <- custom(params, first, today),
           nil <- last_days(params["days"], today) do
        preset(@default, today)
      end

    from = Enum.max([from, first], Date)
    %{key: key, label: label(key, from, to, today), from: from, to: to, first: first}
  end

  defp preset("today", today), do: {"today", today, today}
  defp preset("yesterday", today), do: {"yesterday", Date.add(today, -1), Date.add(today, -1)}
  defp preset("month", today), do: {"month", Date.beginning_of_month(today), today}

  defp preset("last_month", today) do
    last = today |> Date.beginning_of_month() |> Date.add(-1)
    {"last_month", Date.beginning_of_month(last), last}
  end

  defp preset(key, today) when key in ["7d", "30d", "90d", "180d"] do
    {n, "d"} = Integer.parse(key)
    {key, Date.add(today, 1 - n), today}
  end

  defp preset(_, _), do: nil

  defp custom(%{"from" => from, "to" => to}, first, today)
       when is_binary(from) and is_binary(to) do
    with {:ok, a} <- Date.from_iso8601(from), {:ok, b} <- Date.from_iso8601(to) do
      clamp = fn d -> d |> max_date(first) |> min_date(today) end
      [a, b] = Enum.sort([clamp.(a), clamp.(b)], Date)
      {"custom", a, b}
    else
      _ -> nil
    end
  end

  defp custom(_, _, _), do: nil

  defp last_days(days, today) when is_binary(days) do
    case Integer.parse(days) do
      {n, ""} when n in 1..@max_days ->
        key = "#{n}d"
        {if(Map.has_key?(@labels, key), do: key, else: "custom"), Date.add(today, 1 - n), today}

      _ ->
        nil
    end
  end

  defp last_days(_, _), do: nil

  defp label("custom", from, to, today) do
    if from == to do
      short(from, today)
    else
      "#{short(from, today)} – #{short(to, today)}"
    end
  end

  defp label(key, _, _, _), do: Map.fetch!(@labels, key)

  defp short(date, today) do
    Calendar.strftime(date, if(date.year == today.year, do: "%b %-d", else: "%b %-d, %Y"))
  end

  defp max_date(a, b), do: Enum.max([a, b], Date)
  defp min_date(a, b), do: Enum.min([a, b], Date)
end
