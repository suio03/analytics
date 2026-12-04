defmodule Plausible.Stats.CumulativeVisitors do
  @moduledoc """
  Running count of unique visitors over a day: for each hour, the visitors seen
  from the start of the query's range up to the end of that hour. A visitor is
  counted once, in the hour they were first seen.
  """
  use Plausible.ClickhouseRepo
  use Plausible.Stats.SQL.Fragments
  import Ecto.Query, only: [from: 2, subquery: 1]

  alias Plausible.Stats.SQL.WhereBuilder

  @doc """
  Values aligned with `labels` (hour labels formatted `YYYY-MM-DD HH:00:00` in
  the query's timezone). Hours after `present_index` are nil.
  """
  def by_hour(site, query, labels, present_index) do
    {first_datetime, last_datetime} = Plausible.Stats.Time.utc_boundaries(query, site)

    first_seen =
      from e in "events_v2",
        where: e.site_id == ^site.id,
        where: e.timestamp >= ^first_datetime,
        where: e.timestamp <= ^last_datetime,
        where: ^WhereBuilder.filter_traffic(query),
        group_by: e.user_id,
        select: %{first_seen: min(e.timestamp)}

    new_by_hour =
      from(f in subquery(first_seen),
        group_by: selected_as(:hour),
        select: %{
          hour:
            selected_as(
              fragment(
                "formatDateTime(toStartOfHour(?), '%Y-%m-%d %H:00:00')",
                to_timezone(f.first_seen, ^query.timezone)
              ),
              :hour
            ),
          visitors: fragment("count()")
        }
      )
      |> ClickhouseRepo.all()
      |> Map.new(&{&1.hour, &1.visitors})

    labels
    |> Enum.with_index()
    |> Enum.map_reduce(0, fn {label, index}, total ->
      total = total + Map.get(new_by_hour, label, 0)

      if present_index && index > present_index do
        {nil, total}
      else
        {total, total}
      end
    end)
    |> elem(0)
  end
end
