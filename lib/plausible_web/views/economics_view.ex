defmodule PlausibleWeb.EconomicsView do
  use PlausibleWeb, :view

  defdelegate frame(assigns), to: PlausibleWeb.Components.SiteFrame
  defdelegate csrf(), to: PlausibleWeb.Components.SiteFrame

  def path(site, suffix \\ ""), do: "/#{URI.encode_www_form(site.domain)}/economics#{suffix}"

  def usd(nil), do: "—"
  def usd(n) when n == 0, do: "$0"
  def usd(n) when n < 0, do: "-" <> usd(-n)
  def usd(n) when abs(n) < 1, do: "$" <> :erlang.float_to_binary(n / 1, decimals: 2)
  def usd(n) when abs(n) < 100, do: "$" <> :erlang.float_to_binary(n / 1, decimals: 2)
  def usd(n), do: "$" <> Integer.to_string(round(n))

  def per(nil), do: "—"
  def per(n), do: "$" <> :erlang.float_to_binary(n / 1, decimals: 2)

  def pct(nil), do: "—"
  def pct(n), do: "#{round(n * 100)}%"

  def times(nil), do: "—"
  def times(n) when n >= 10, do: "#{round(n)}×"
  def times(n), do: :erlang.float_to_binary(n / 1, decimals: 1) <> "×"

  def generated(iso, tz) do
    case DateTime.from_iso8601(if is_binary(iso), do: iso, else: "") do
      {:ok, dt, _} ->
        dt |> DateTime.shift_zone!(tz || "Etc/UTC") |> Calendar.strftime("%b %-d · %H:%M")

      _ ->
        "—"
    end
  end

  # Sources the app names without a host (utm_source / ?ref=), shown with that site's favicon.
  @source_domains %{
    "google" => {"Google", "google.com"},
    "bing" => {"Bing", "bing.com"},
    "chatgpt.com" => {"ChatGPT", "chatgpt.com"},
    "sunodownloader" => {"Suno Downloader", "sunodownloader.io"},
    "taaft" => {"There's An AI For That", "theresanaiforthat.com"},
    "taaft_feat" => {"There's An AI For That · featured", "theresanaiforthat.com"},
    "muzix" => {"Muzix", "muzix.app"},
    "ordalin" => {"Ordalin", "ordalin.com"},
    "ios_app" => {"iOS app", "apple.com"}
  }

  @doc "{label, favicon domain or nil, Heroicon name or nil} for a source row."
  def source_meta("(direct or unknown)"), do: {"Direct or unknown", nil, :cursor_arrow_rays}
  def source_meta("(before tracking)"), do: {"Before source tracking", nil, :clock}
  def source_meta("email"), do: {"Email", nil, :envelope}

  def source_meta(key) do
    case Map.fetch(@source_domains, key) do
      {:ok, {label, domain}} ->
        {label, domain, nil}

      :error ->
        {key, if(String.contains?(key, "."), do: key), if(!String.contains?(key, "."), do: :link)}
    end
  end

  attr(:key, :string, required: true)

  def source_label(assigns) do
    {label, domain, icon} = source_meta(assigns.key)
    assigns = assign(assigns, label: label, domain: domain, icon: icon)

    ~H"""
    <span class="flex items-center gap-3">
      <img
        :if={@domain}
        src={"/favicon/sources/#{URI.encode_www_form(@domain)}"}
        alt=""
        width="16"
        height="16"
        loading="lazy"
        class="w-4 h-4 shrink-0 rounded-sm"
      />
      <span
        :if={!@domain}
        class="w-4 h-4 shrink-0 text-gray-400 dark:text-gray-500"
        aria-hidden="true"
      >
        <Heroicons.cursor_arrow_rays :if={@icon == :cursor_arrow_rays} class="w-4 h-4" />
        <Heroicons.clock :if={@icon == :clock} class="w-4 h-4" />
        <Heroicons.envelope :if={@icon == :envelope} class="w-4 h-4" />
        <Heroicons.link :if={@icon == :link} class="w-4 h-4" />
      </span>
      <span title={@key}><%= @label %></span>
    </span>
    """
  end

  @doc "Plan, or the last thing bought, and the platform the account was made on."
  def payer_plan(r) do
    what = sku_label(r["plan"] || r["lastSku"])
    platform = %{"ios" => "iOS", "android" => "Android", "web" => "Web"}[r["platform"]]
    [what, platform] |> Enum.reject(&is_nil/1) |> Enum.join(" · ")
  end

  # creator_monthly → Creator monthly, pack_240 → 240 credits, gift_song_video → Gift song video
  defp sku_label(nil), do: nil

  defp sku_label("pack_" <> n), do: "#{n} credits"

  defp sku_label(sku) do
    sku |> String.replace("_", " ") |> String.capitalize()
  end

  def short_date(nil, _), do: "—"

  def short_date(unix, tz) when is_number(unix) do
    unix
    |> trunc()
    |> DateTime.from_unix!()
    |> DateTime.shift_zone!(tz || "Etc/UTC")
    |> Calendar.strftime("%b %-d")
  end

  attr(:code, :string, default: nil)
  attr(:from, :string, default: nil)

  @doc "Flag and name of an ISO country code; the tooltip says where it came from."
  def country(assigns) do
    c = assigns.code && Location.Country.get_country(assigns.code)
    assigns = assign(assigns, c: c)

    ~H"""
    <span :if={!@code} class="text-gray-400">—</span>
    <span :if={@code} title={if @from, do: "#{@code} · from #{@from}", else: @code}>
      <%= if @c, do: "#{@c.flag} #{@c.name}", else: @code %>
    </span>
    """
  end

  @doc "Short name of an IANA zone for labels: Australia/Melbourne → Melbourne, Etc/UTC → UTC."
  def tz_label(tz) when is_binary(tz) do
    tz |> String.split("/") |> List.last() |> String.replace("_", " ")
  end

  def tz_label(_), do: "UTC"

  attr(:id, :string, required: true)
  attr(:title, :string, required: true)
  attr(:collapsed, :boolean, default: false, doc: "Collapsed until the viewer opens it")
  slot(:inner_block, required: true)

  @doc """
  A report section: a handle that drags it (or moves it with the arrow keys) and a title that
  collapses it. `reorder_script/1` restores the viewer's order and open/closed state.
  """
  def section(assigns) do
    ~H"""
    <section data-economics-section={@id} data-collapsed-default={to_string(@collapsed)} class="mb-10">
      <div class="flex items-center gap-2 mb-1">
        <button
          type="button"
          data-economics-handle
          title="Drag to reorder (or focus and use the arrow keys)"
          aria-label={"Move #{@title}"}
          class="-ml-1 p-1 rounded cursor-grab active:cursor-grabbing text-gray-300 hover:text-gray-500 dark:text-gray-600 dark:hover:text-gray-400 focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-500"
        >
          <Heroicons.bars_2 class="w-4 h-4" />
        </button>
        <h2 class="text-lg font-semibold">
          <button
            type="button"
            data-economics-toggle
            aria-expanded={to_string(!@collapsed)}
            aria-controls={"economics-#{@id}"}
            class="group flex items-center gap-1.5 rounded hover:text-indigo-600 dark:hover:text-indigo-400 focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-500"
          >
            <%= @title %>
            <Heroicons.chevron_down
              data-economics-chevron
              class={[
                "w-4 h-4 text-gray-400 transition-transform group-hover:text-indigo-500",
                @collapsed && "-rotate-90"
              ]}
            />
          </button>
        </h2>
      </div>
      <div id={"economics-#{@id}"} data-economics-body class={[@collapsed && "hidden"]}>
        <%= render_slot(@inner_block) %>
      </div>
    </section>
    """
  end

  @doc """
  Restores the viewer's section order and which sections are collapsed (kept in this browser, the
  same on every site), lets them drag sections by their handle or move a focused handle with the
  arrow keys, collapse a section from its title, and show the sources folded into "Other".
  """
  def reorder_script(assigns) do
    ~H"""
    <script>
      (function () {
        var KEY = "economics-section-order-v2";
        var COLLAPSED = "economics-collapsed";
        var box = document.querySelector("[data-economics-sections]");
        if (!box) return;
        function sections() {
          return Array.prototype.filter.call(box.children, function (el) {
            return el.hasAttribute("data-economics-section");
          });
        }
        function idOf(el) { return el.getAttribute("data-economics-section"); }
        function save() {
          try { localStorage.setItem(KEY, JSON.stringify(sections().map(idOf))); } catch (e) {}
        }
        try {
          var saved = JSON.parse(localStorage.getItem(KEY) || "[]");
          if (Array.isArray(saved)) {
            var all = sections();
            // A section newer than the saved order goes right after the one before it on the page.
            var rank = function (el) {
              var i = saved.indexOf(idOf(el));
              if (i >= 0) return i;
              var at = all.indexOf(el);
              for (var p = at - 1; p >= 0; p--) {
                var j = saved.indexOf(idOf(all[p]));
                if (j >= 0) return j + 0.5 + at / 1000;
              }
              return at / 1000 - 1;
            };
            all.slice().sort(function (a, b) { return rank(a) - rank(b); }).forEach(function (el) { box.appendChild(el); });
          }
        } catch (e) {}

        var collapsed = {};
        try {
          var c = JSON.parse(localStorage.getItem(COLLAPSED) || "{}");
          if (c && typeof c === "object" && !Array.isArray(c)) collapsed = c;
        } catch (e) {}
        function setCollapsed(el, closed) {
          var body = el.querySelector("[data-economics-body]");
          var toggle = el.querySelector("[data-economics-toggle]");
          var chevron = el.querySelector("[data-economics-chevron]");
          body.classList.toggle("hidden", closed);
          toggle.setAttribute("aria-expanded", closed ? "false" : "true");
          if (chevron) chevron.classList.toggle("-rotate-90", closed);
        }
        sections().forEach(function (el) {
          if (typeof collapsed[idOf(el)] === "boolean") setCollapsed(el, collapsed[idOf(el)]);
        });
        box.addEventListener("click", function (e) {
          var more = e.target.closest("[data-economics-more]");
          if (more) {
            var table = more.closest("tbody");
            table.querySelectorAll("[data-economics-minor]").forEach(function (r) { r.classList.remove("hidden"); });
            more.closest("tr").remove();
            return;
          }
          var toggle = e.target.closest("[data-economics-toggle]");
          if (!toggle) return;
          var el = toggle.closest("[data-economics-section]");
          var closed = toggle.getAttribute("aria-expanded") === "true";
          setCollapsed(el, closed);
          var fallback = el.getAttribute("data-collapsed-default") === "true";
          if (closed === fallback) delete collapsed[idOf(el)]; else collapsed[idOf(el)] = closed;
          try { localStorage.setItem(COLLAPSED, JSON.stringify(collapsed)); } catch (e) {}
        });

        var dragging = null;
        box.addEventListener("pointerdown", function (e) {
          var handle = e.target.closest("[data-economics-handle]");
          if (handle) handle.closest("[data-economics-section]").draggable = true;
        });
        box.addEventListener("pointerup", function () {
          sections().forEach(function (el) { el.draggable = false; });
        });
        box.addEventListener("dragstart", function (e) {
          dragging = e.target.closest("[data-economics-section]");
          if (!dragging) return;
          e.dataTransfer.effectAllowed = "move";
          e.dataTransfer.setData("text/plain", idOf(dragging));
          dragging.classList.add("opacity-50");
        });
        box.addEventListener("dragover", function (e) {
          if (!dragging) return;
          e.preventDefault();
          var before = sections().find(function (el) {
            var r = el.getBoundingClientRect();
            return el !== dragging && e.clientY < r.top + r.height / 2;
          });
          if (before) { if (dragging.nextElementSibling !== before) box.insertBefore(dragging, before); }
          else if (box.lastElementChild !== dragging) box.appendChild(dragging);
        });
        box.addEventListener("drop", function (e) { if (dragging) e.preventDefault(); });
        box.addEventListener("dragend", function () {
          if (!dragging) return;
          dragging.classList.remove("opacity-50");
          dragging.draggable = false;
          dragging = null;
          save();
        });
        box.addEventListener("keydown", function (e) {
          var handle = e.target.closest("[data-economics-handle]");
          if (!handle || (e.key !== "ArrowUp" && e.key !== "ArrowDown")) return;
          e.preventDefault();
          var el = handle.closest("[data-economics-section]");
          if (e.key === "ArrowUp" && el.previousElementSibling) box.insertBefore(el, el.previousElementSibling);
          if (e.key === "ArrowDown" && el.nextElementSibling) box.insertBefore(el.nextElementSibling, el);
          handle.focus();
          el.scrollIntoView({ block: "nearest" });
          save();
        });
      })();
    </script>
    """
  end

  @doc "The page's path for a period (a preset's key, or the two dates of a custom one)."
  def period_path(site, period, opts \\ []) do
    query =
      if period.key == "custom",
        do: [period: "custom", from: Date.to_iso8601(period.from), to: Date.to_iso8601(period.to)],
        else: [period: period.key]

    query = if opts[:refresh], do: query ++ [refresh: 1], else: query
    path(site, "?" <> URI.encode_query(query))
  end

  @doc "The days a report covers, for the page's subtitle: \"Nov 3 – Dec 2 (UTC days)\"."
  def period_days(%{"format" => 2}, period) do
    if period.from == period.to,
      do: "#{Calendar.strftime(period.from, "%b %-d")} (UTC day)",
      else:
        "#{Calendar.strftime(period.from, "%b %-d")} – #{Calendar.strftime(period.to, "%b %-d")} (UTC days)"
  end

  def period_days(report, _), do: "last #{report["days"]} UTC days"

  attr(:site, :any, required: true)
  attr(:period, :map, required: true)

  attr(:limited, :boolean,
    default: false,
    doc: "The app computes the report itself, only for the last N days"
  )

  @doc """
  The period menu, with the dashboard's presets and a custom range. Every choice is a link (or a
  GET form), so the period lives in the URL and the whole page follows it.
  """
  def period_picker(assigns) do
    groups =
      for group <- Plausible.Economics.Period.presets(),
          group =
            Enum.reject(group, fn {key, _} ->
              assigns.limited and key in ["yesterday", "last_month"]
            end),
          group != [],
          do: group

    assigns = assign(assigns, groups: groups, today: Date.utc_today())

    ~H"""
    <details data-economics-period class="relative">
      <summary
        style="list-style: none"
        class="flex items-center justify-between gap-3 min-w-[11rem] px-3 py-2 rounded-md cursor-pointer select-none bg-gray-100 dark:bg-gray-800 font-medium hover:bg-gray-200 dark:hover:bg-gray-700 focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-500"
      >
        <span><%= @period.label %></span>
        <Heroicons.chevron_down class="w-4 h-4 text-gray-500" />
      </summary>
      <div class="absolute right-0 z-20 mt-2 w-64 rounded-lg border border-gray-200 dark:border-gray-700 bg-white dark:bg-gray-800 shadow-lg divide-y divide-gray-100 dark:divide-gray-700">
        <div :for={group <- @groups} class="py-1">
          <a
            :for={{key, label} <- group}
            href={path(@site, "?period=#{key}")}
            aria-current={if key == @period.key, do: "true"}
            class={[
              "block px-4 py-2 hover:bg-gray-50 dark:hover:bg-gray-700",
              if(key == @period.key, do: "font-bold", else: "text-gray-700 dark:text-gray-200")
            ]}
          >
            <%= label %>
          </a>
        </div>
        <form :if={!@limited} method="get" action={path(@site)} class="px-4 py-3">
          <input type="hidden" name="period" value="custom" />
          <p class={["mb-2", if(@period.key == "custom", do: "font-bold")]}>Custom Range</p>
          <div class="flex items-center gap-2 text-gray-500">
            <input
              type="date"
              name="from"
              required
              aria-label="From (UTC day)"
              value={Date.to_iso8601(@period.from)}
              min={Date.to_iso8601(@period.first)}
              max={Date.to_iso8601(@today)}
              class="w-full rounded-md border-gray-300 dark:border-gray-600 dark:bg-gray-800 py-1 px-2 text-sm"
            />
          </div>
          <div class="mt-2 flex items-center gap-2 text-gray-500">
            <input
              type="date"
              name="to"
              required
              aria-label="To (UTC day)"
              value={Date.to_iso8601(@period.to)}
              min={Date.to_iso8601(@period.first)}
              max={Date.to_iso8601(@today)}
              class="w-full rounded-md border-gray-300 dark:border-gray-600 dark:bg-gray-800 py-1 px-2 text-sm"
            />
          </div>
          <button type="submit" class="button mt-3 w-full justify-center">Apply</button>
        </form>
      </div>
    </details>
    <style>
      [data-economics-period] > summary::-webkit-details-marker { display: none; }
    </style>
    <script>
      (function () {
        var menu = document.querySelector("[data-economics-period]");
        if (!menu) return;
        document.addEventListener("click", function (e) {
          if (menu.open && !menu.contains(e.target)) menu.open = false;
        });
        document.addEventListener("keydown", function (e) {
          if (e.key === "Escape" && menu.open) { menu.open = false; menu.querySelector("summary").focus(); }
        });
      })();
    </script>
    """
  end

  attr(:usage, :map, required: true)
  attr(:daily, :list, required: true, doc: "The report's rows per day, newest first")
  attr(:today, :string, default: nil)

  @doc """
  The "Model cost" section for the page's period: what free and paying users cost, a bar per day
  (hover for that day's cost, sign-ups, orders and revenue) and what the cost was spent on.
  """
  def usage(assigns) do
    days = Enum.reverse(assigns.daily)
    total = assigns.usage["free"] + assigns.usage["paid"]
    top = days |> Enum.map(&(&1["freeUsd"] + &1["paidUsd"])) |> Enum.max(fn -> 0 end)

    assigns = assign(assigns, days: days, total: total, top: top, count: length(days))

    ~H"""
    <div class="grid grid-cols-1 sm:grid-cols-3 rounded-xl border border-gray-200 dark:border-gray-700 bg-white dark:bg-gray-800 divide-y sm:divide-y-0 sm:divide-x divide-gray-100 dark:divide-gray-700">
      <.cost_tile
        label="Free users"
        color="#f59e0b"
        value={cost(@usage["free"])}
        note={per_account(@usage["free"], @usage["freeAccounts"])}
      />
      <.cost_tile
        label="Paying users"
        color="#6366f1"
        value={cost(@usage["paid"])}
        note={per_account(@usage["paid"], @usage["paidAccounts"])}
      />
      <.cost_tile
        label="Total"
        value={cost(@total)}
        note={
          cond do
            @total == 0 -> "No model cost"
            @count > 1 -> "#{cost(@total / @count)} a day over #{@count} days"
            true -> "#{pct(@usage["free"] / @total)} from free users"
          end
        }
      />
    </div>

    <div
      :if={@count > 1}
      class="mt-4 p-5 rounded-xl border border-gray-200 dark:border-gray-700 bg-white dark:bg-gray-800"
    >
      <div class="flex items-end gap-px h-28">
        <div
          :for={d <- @days}
          class="flex-1 h-full flex flex-col justify-end hover:bg-gray-50 dark:hover:bg-gray-700"
          title={day_title(d, @today)}
        >
          <div style={"height:#{bar(d["paidUsd"], @top)}%;background:#6366f1"}></div>
          <div style={"height:#{bar(d["freeUsd"], @top)}%;background:#f59e0b"}></div>
        </div>
      </div>
      <div class="mt-2 flex justify-between text-xs text-gray-500 tabular-nums">
        <span><%= day_label(List.first(@days)["day"]) %></span>
        <span>Highest day <%= cost(@top) %> · hover a bar for that day</span>
        <span>
          <%= day_label(List.last(@days)["day"]) %><%= if List.last(@days)["day"] == @today,
            do: " · so far" %>
        </span>
      </div>
    </div>

    <div
      :if={@usage["labelled"] and @usage["kinds"] != []}
      class="mt-4 rounded-xl border border-gray-200 dark:border-gray-700 bg-white dark:bg-gray-800 overflow-x-auto"
    >
      <table class="w-full text-sm text-left tabular-nums">
        <thead class="bg-gray-50 dark:bg-gray-850 text-xs text-gray-500 dark:text-gray-400">
          <tr>
            <th class="px-5 py-3">Spent on</th>
            <th class="px-4 py-3 text-right">Free users</th>
            <th class="px-4 py-3 text-right">Paying users</th>
            <th class="px-4 py-3 text-right">Total</th>
            <th class="px-4 py-3 text-right">Share</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-gray-100 dark:divide-gray-700">
          <tr :for={k <- @usage["kinds"]}>
            <td class="px-5 py-3 font-medium"><%= k["label"] %></td>
            <td class="px-4 py-3 text-right"><%= cost(k["free"]) %></td>
            <td class="px-4 py-3 text-right"><%= cost(k["paid"]) %></td>
            <td class="px-4 py-3 text-right"><%= cost(k["free"] + k["paid"]) %></td>
            <td class="px-4 py-3 text-right text-gray-500">
              <%= pct((k["free"] + k["paid"]) / @total) %>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="mt-3 text-xs text-gray-500 dark:text-gray-400">
      UTC days. A cost counts as a paying user's from that account's first paid order on; before it, as a free user's.
    </p>
    """
  end

  attr(:label, :string, required: true)
  attr(:value, :string, required: true)
  attr(:note, :string, required: true)
  attr(:color, :string, default: nil)

  defp cost_tile(assigns) do
    ~H"""
    <div class="p-5">
      <p class="flex items-center gap-2 text-xs text-gray-500 dark:text-gray-400">
        <span :if={@color} class="w-2 h-2 rounded-full" style={"background:#{@color}"}></span>
        <%= @label %>
      </p>
      <p class="mt-2 text-2xl font-semibold tabular-nums"><%= @value %></p>
      <p class="mt-2 text-xs text-gray-500 tabular-nums"><%= @note %></p>
    </div>
    """
  end

  @doc "A model cost: cents below $100, whole dollars from there."
  def cost(n) when n == 0, do: "$0"
  def cost(n) when n >= 100, do: "$" <> Integer.to_string(round(n))
  def cost(n), do: "$" <> :erlang.float_to_binary(n / 1, decimals: 2)

  defp per_account(_, 0), do: "No accounts"
  defp per_account(usd, 1), do: "1 account · #{cost(usd)} each"
  defp per_account(usd, n), do: "#{n} accounts · #{cost(usd / n)} each"

  defp bar(_, top) when top == 0, do: 0
  defp bar(n, top), do: Float.round(n / top * 100, 1)

  defp day_label(iso), do: iso |> Date.from_iso8601!() |> Calendar.strftime("%b %-d")

  defp day_title(d, today) do
    plural = fn n, one, many -> "#{n} #{if n == 1, do: one, else: many}" end

    Enum.join(
      [
        day_label(d["day"]) <> if(d["day"] == today, do: " (so far)", else: ""),
        "free #{cost(d["freeUsd"])}",
        "paying #{cost(d["paidUsd"])}",
        plural.(d["signups"], "sign-up", "sign-ups"),
        plural.(d["orders"], "order", "orders"),
        "revenue #{usd(d["revenue"])}"
      ],
      " · "
    )
  end

  attr(:payers, :list, required: true)

  @doc "The paying users' source filter: every source in the list with how many accounts it has."
  def payer_filter(assigns) do
    sources =
      assigns.payers
      |> Enum.frequencies_by(& &1["source"])
      |> Enum.sort_by(fn {key, n} -> {-n, key} end)
      |> Enum.map(fn {key, n} -> {key, elem(source_meta(key), 0), n} end)

    assigns = assign(assigns, sources: sources)

    ~H"""
    <div :if={length(@sources) > 1} class="mb-3 flex items-center gap-2 text-sm">
      <label for="economics-payer-source" class="text-gray-500 dark:text-gray-400">Source</label>
      <select
        id="economics-payer-source"
        data-payer-source
        class="rounded-md border-gray-300 dark:border-gray-600 dark:bg-gray-800 py-1 pl-2 pr-8 text-sm"
      >
        <option value="">All sources · <%= length(@payers) %></option>
        <option :for={{key, label, n} <- @sources} value={key}><%= label %> · <%= n %></option>
      </select>
    </div>
    """
  end

  @doc """
  Pages the paying users table in the browser, #{15} accounts a page, and applies the source
  filter; every row is in the page, so neither asks the app again.
  """
  def payer_pager(assigns) do
    ~H"""
    <div data-payer-pager class="hidden mt-3">
      <div class="flex items-center justify-between text-sm text-gray-500 dark:text-gray-400">
        <span data-payer-count class="tabular-nums"></span>
        <span class="flex gap-2">
          <button
            type="button"
            data-payer-prev
            class="px-3 py-1 rounded-md border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-800 hover:text-indigo-600 disabled:opacity-40 disabled:hover:text-gray-500"
          >
            Previous
          </button>
          <button
            type="button"
            data-payer-next
            class="px-3 py-1 rounded-md border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-800 hover:text-indigo-600 disabled:opacity-40 disabled:hover:text-gray-500"
          >
            Next
          </button>
        </span>
      </div>
    </div>
    <script>
      (function () {
        var PAGE = 15;
        var rows = Array.prototype.slice.call(document.querySelectorAll("[data-payer-row]"));
        var pager = document.querySelector("[data-payer-pager]");
        if (!rows.length || !pager) return;
        var select = document.querySelector("[data-payer-source]");
        var count = pager.querySelector("[data-payer-count]");
        var prev = pager.querySelector("[data-payer-prev]");
        var next = pager.querySelector("[data-payer-next]");
        var page = 0;
        function draw() {
          var source = select ? select.value : "";
          var shown = rows.filter(function (r) { return !source || r.getAttribute("data-source") === source; });
          var pages = Math.max(Math.ceil(shown.length / PAGE), 1);
          page = Math.min(Math.max(page, 0), pages - 1);
          rows.forEach(function (r) { r.classList.add("hidden"); });
          shown.slice(page * PAGE, (page + 1) * PAGE).forEach(function (r) { r.classList.remove("hidden"); });
          pager.classList.toggle("hidden", shown.length <= PAGE);
          count.textContent = (page * PAGE + 1) + "–" + Math.min((page + 1) * PAGE, shown.length) + " of " + shown.length;
          prev.disabled = page === 0;
          next.disabled = page >= pages - 1;
        }
        prev.addEventListener("click", function () { page--; draw(); });
        next.addEventListener("click", function () { page++; draw(); });
        if (select) select.addEventListener("change", function () { page = 0; draw(); });
        draw();
      })();
    </script>
    """
  end

  @doc "A free quota amount in its unit (dollars of model cost or a count)."
  def quota_value(n, "usd"), do: usd(n)
  def quota_value(n, _), do: Integer.to_string(round(n))

  @doc "Share of a quota used, 0..1."
  def quota_share(used, limit) when is_number(limit) and limit > 0, do: min(used / limit, 1.0)
  def quota_share(_, _), do: 0.0

  @doc "Bar and text color of a quota: red when full, amber from 80%."
  def quota_color(used, limit) do
    share = if limit > 0, do: used / limit, else: 0

    cond do
      share >= 1 -> {"bg-red-500", "text-red-600 dark:text-red-400 font-semibold"}
      share >= 0.8 -> {"bg-amber-500", "text-amber-600 dark:text-amber-400 font-semibold"}
      true -> {"bg-indigo-500", ""}
    end
  end

  @doc "HH:MM of a unix second in a timezone."
  def local_time(unix, tz) when is_number(unix) do
    unix
    |> round()
    |> DateTime.from_unix!()
    |> DateTime.shift_zone!(tz || "Etc/UTC")
    |> Calendar.strftime("%H:%M")
  end

  def local_time(_, _), do: "—"

  @doc "HH:MM in a timezone at which the next UTC day starts (moves with daylight saving)."
  def utc_day_start(tz, now \\ System.os_time(:second)) do
    local_time((div(now, 86_400) + 1) * 86_400, tz)
  end

  @doc "On how many of the days before today a quota (by index) filled up."
  def days_full(fq, index) do
    fq["days"]
    |> Enum.reject(&(&1["day"] == fq["today"]))
    |> Enum.count(&(Enum.at(&1["cells"], index)["fullAt"] != nil))
  end

  @doc "How often a quota filled up on the days before today."
  def full_days_label(0, 1), do: "Not full yesterday"
  def full_days_label(1, 1), do: "Also full yesterday"
  def full_days_label(0, past), do: "Not full in the last #{past} days"
  def full_days_label(full, past), do: "Full on #{full} of the last #{past} days"

  @doc "Days before today that a quota history covers."
  def past_quota_days(fq), do: Enum.count(fq["days"], &(&1["day"] != fq["today"]))

  @doc "Time left until a unix second, as \"5h 12m\"."
  def time_left(at, now \\ System.os_time(:second)) do
    mins = max(div(at - now, 60), 0)
    if mins >= 60, do: "#{div(mins, 60)}h #{rem(mins, 60)}m", else: "#{mins}m"
  end

  @doc "Red below 1×, amber below 3×; a young cohort (still filling) is not colored."
  def payback_class(nil, _), do: "text-gray-400"
  def payback_class(_, false), do: "text-gray-500"
  def payback_class(n, true) when n < 1, do: "text-red-600 dark:text-red-400 font-semibold"
  def payback_class(n, true) when n < 3, do: "text-amber-600 dark:text-amber-400 font-semibold"
  def payback_class(_, true), do: "text-emerald-600 dark:text-emerald-400 font-semibold"

  attr(:row, :map, required: true)
  attr(:colored, :boolean, default: true, doc: "Color the payback (enough sign-ups to judge)")
  attr(:minor, :boolean, default: false, doc: "Folded into Other until the viewer shows it")
  slot(:label, required: true)

  def source_row(assigns) do
    ~H"""
    <tr data-economics-minor={@minor} class={[@minor && "hidden"]}>
      <td class="px-5 py-3 font-medium"><%= render_slot(@label) %></td>
      <td class="px-4 py-3 text-right"><%= @row["signups"] %></td>
      <td class="px-4 py-3 text-right"><%= usd(@row["freeUsd"]) %></td>
      <td class="px-4 py-3 text-right"><%= per(@row["freePerSignup"]) %></td>
      <td class="px-4 py-3 text-right"><%= usd(@row["revenue"]) %></td>
      <td class="px-4 py-3 text-right"><%= @row["buyers"] %></td>
      <td class={["px-4 py-3 text-right", payback_class(@row["payback"], @colored)]}>
        <%= times(@row["payback"]) %>
      </td>
    </tr>
    """
  end

  attr(:label, :string, required: true)
  attr(:value, :string, required: true)
  attr(:note, :string, default: nil)
  attr(:value_class, :any, default: nil)

  def stat(assigns) do
    ~H"""
    <div class="p-5">
      <p class="text-xs text-gray-500 dark:text-gray-400"><%= @label %></p>
      <p class={["mt-2 text-2xl font-semibold tabular-nums", @value_class]}><%= @value %></p>
      <p :if={@note} class="mt-2 text-xs text-gray-500"><%= @note %></p>
    </div>
    """
  end
end
