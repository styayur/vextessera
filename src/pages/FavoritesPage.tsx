import { useEffect, useMemo, useState } from "react";
import { ExternalLink, Search, Star } from "lucide-react";
import { useSearchStore } from "../stores/searchStore";
import * as cmd from "../lib/commands";
import { Badge } from "../components/ui";
import { useT, typeLabelKey } from "../lib/i18n";
import { attempt } from "../stores/noticeStore";

export default function FavoritesPage() {
  const t = useT();
  const favorites = useSearchStore((s) => s.favorites);
  const toggleFavorite = useSearchStore((s) => s.toggleFavorite);
  const [q, setQ] = useState("");
  const [source, setSource] = useState("all");

  const labels = useSearchStore(s => s.favoriteSources);
  const total = useSearchStore(s => s.favoriteIds.size);
  const expand = useSearchStore(s => s.expandFavorites);
  const sources = useMemo(() => [...labels.keys()], [labels]);
  const [limit, setLimit] = useState(32);
  const filtering = Boolean(q.trim()) || source !== "all";
  useEffect(() => {
    if ((filtering || limit > favorites.length) && total > favorites.length)
      void attempt(expand);
  }, [filtering, total, favorites, limit, expand]);
  useEffect(() => setLimit(32), [q, source]);
  useEffect(() => { if (source !== "all" && !sources.includes(source)) setSource("all"); }, [sources, source]);

  const filtered = useMemo(() => {
    const query = q.trim().toLowerCase();
    if (!filtering) return favorites;
    return favorites.filter((f) => {
      const hay = `${f.result.title} ${f.result.description ?? ""} ${f.result.source_name} ${f.result.tags.join(" ")}`.toLowerCase();
      const matchesQ = query.length === 0 || hay.includes(query);
      const matchesS = source === "all" || f.result.source_id === source;
      return matchesQ && matchesS;
    });
  }, [favorites, q, source, filtering]);

  return (
    <div className="flex h-full flex-col">
      <div className="flex items-center gap-2 border-b border-edge-light bg-panel px-3 py-2 dark:border-edge-dark dark:bg-surface-dark">
        <div className="flex max-w-md flex-1 items-center gap-2 rounded-md border border-edge-light px-2 dark:border-edge-dark">
          <Search className="h-4 w-4 text-muted" />
          <input
            value={q}
            onChange={(e) => setQ(e.target.value)}
            placeholder={t("fav.searchPlaceholder")}
            className="h-8 w-full bg-transparent text-sm outline-none placeholder:text-muted dark:text-ink"
          />
        </div>
        <select
          aria-label={t("fav.allSources")}
          value={source}
          onChange={(e) => setSource(e.target.value)}
          className="h-8 rounded-md border border-edge-light bg-panel px-2 text-[12px] text-muted dark:border-edge-dark dark:bg-surface-dark dark:text-ink"
        >
          <option value="all">{t("fav.allSources")}</option>
          {sources.map((s) => (
            <option key={s} value={s}>
              {labels.get(s) ?? s}
            </option>
          ))}
        </select>
        <span className="ml-auto text-[12px] text-muted">{t("fav.saved", { n: filtering ? filtered.length : total })}</span>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto" onScroll={event => {
        const el = event.currentTarget;
        if (el.scrollTop + el.clientHeight >= el.scrollHeight - 360)
          setLimit(n => n + 32);
      }}>
        {filtered.length === 0 && (
          <div className="flex h-full items-center justify-center text-sm text-muted">
            {t("fav.empty")}
          </div>
        )}
        {filtered.slice(0, limit).map((f) => (
          <div
            key={f.result.id}
            className="group flex items-start gap-3 border-b border-edge-light/70 px-4 py-3 hover:bg-subtle/60 dark:border-edge-dark/70 dark:hover:bg-subtle/50"
          >
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-2">
                <span className="text-[12px] font-semibold text-muted dark:text-muted">
                  {f.result.source_name}
                </span>
                <Badge tone="muted">{t(typeLabelKey(f.result.result_type))}</Badge>
              </div>
              <div className="truncate text-[14px] font-medium text-ink dark:text-ink">
                {f.result.title}
              </div>
              <div className="truncate text-[11px] text-muted">{f.result.url}</div>
            </div>
            <button
              type="button"
              title={t("row.openWindow")}
              className="rounded p-1.5 text-muted hover:bg-subtle hover:text-accent dark:hover:bg-subtle"
              onClick={() => attempt(() => cmd.openWindow(f.result.url, `${f.result.title} — ${f.result.source_name}`))}
            >
              <ExternalLink className="h-4 w-4" />
            </button>
            <button
              type="button"
              title={t("row.unfavorite")}
              className="rounded p-1.5 text-warning hover:bg-subtle dark:hover:bg-subtle"
              onClick={() => toggleFavorite(f.result)}
            >
              <Star className="h-4 w-4" fill="currentColor" />
            </button>
          </div>
        ))}
      </div>
    </div>
  );
}
