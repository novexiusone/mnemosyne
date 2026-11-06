import { useRef, useState, type KeyboardEvent, type MouseEvent } from "react";
import { Pause, Play } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";

const SPEEDS = [1, 1.25, 1.5, 0.75];

/** A card with several recordings plays one at a time. */
let playingNow: HTMLAudioElement | null = null;

function formatTime(seconds: number) {
  const whole = Math.floor(seconds);
  return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, "0")}`;
}

/** Built from spans because Markdown renders media inside a paragraph. */
export function AudioPlayer({ src }: { src: string }) {
  const { t } = useI18n();
  const audio = useRef<HTMLAudioElement>(null);
  const [playing, setPlaying] = useState(false);
  const [position, setPosition] = useState(0);
  const [duration, setDuration] = useState(0);
  const [speed, setSpeed] = useState(SPEEDS[0]);
  const [failed, setFailed] = useState(false);
  const ready = duration > 0;

  function readDuration() {
    const value = audio.current?.duration ?? 0;
    setDuration(Number.isFinite(value) ? value : 0);
  }

  function togglePlaying(event: MouseEvent<HTMLButtonElement>) {
    const element = audio.current;
    if (!element) return;
    // A mouse click must not leave focus here: Space belongs to the review screen again.
    if (event.detail > 0) event.currentTarget.blur();
    if (element.paused) void element.play().catch(() => setFailed(true));
    else element.pause();
  }

  function seek(value: number) {
    if (audio.current) audio.current.currentTime = value;
    setPosition(value);
  }

  function nextSpeed() {
    const next = SPEEDS[(SPEEDS.indexOf(speed) + 1) % SPEEDS.length];
    if (audio.current) audio.current.playbackRate = next;
    setSpeed(next);
  }

  function keepKeysHere(event: KeyboardEvent) {
    if ([" ", "Enter", "ArrowLeft", "ArrowRight"].includes(event.key)) event.stopPropagation();
  }

  const speedLabel = `${speed}×`;
  return (
    <span
      onKeyDown={keepKeysHere}
      className="my-2 flex h-11 w-full items-center gap-3 rounded-control bg-surface-muted pr-2 pl-1.5 text-foreground"
    >
      <audio
        ref={audio}
        src={src}
        preload="metadata"
        onLoadedMetadata={readDuration}
        onDurationChange={readDuration}
        onTimeUpdate={(event) => setPosition(event.currentTarget.currentTime)}
        onPlay={(event) => {
          if (playingNow !== event.currentTarget) playingNow?.pause();
          playingNow = event.currentTarget;
          setPlaying(true);
        }}
        onPause={() => setPlaying(false)}
        onEnded={() => setPosition(0)}
        onError={() => setFailed(true)}
      />
      <button
        type="button"
        disabled={failed}
        aria-label={t(playing ? "Audio pausieren" : "Audio abspielen")}
        onClick={togglePlaying}
        className="flex size-8 flex-none items-center justify-center rounded-full bg-accent text-accent-foreground transition-opacity duration-(--duration-fast) hover:opacity-85 disabled:opacity-40"
      >
        {playing ? (
          <Pause size={14} fill="currentColor" strokeWidth={0} aria-hidden="true" />
        ) : (
          <Play
            size={14}
            fill="currentColor"
            strokeWidth={0}
            className="ml-0.5"
            aria-hidden="true"
          />
        )}
      </button>
      {failed ? (
        <span className="text-[13px] text-muted">{t("Audio konnte nicht geladen werden")}</span>
      ) : (
        <>
          <input
            type="range"
            min={0}
            max={duration || 1}
            step={0.1}
            value={position}
            disabled={!ready}
            aria-label={t("Position im Audio")}
            aria-valuetext={formatTime(position)}
            onChange={(event) => seek(Number(event.target.value))}
            className="audio-seek"
            style={
              {
                "--seek-progress": `${ready ? (position / duration) * 100 : 0}%`,
              } as React.CSSProperties
            }
          />
          <span className="flex-none text-xs text-muted tabular-nums">
            {formatTime(position)} / {ready ? formatTime(duration) : "–:––"}
          </span>
          <button
            type="button"
            title={t("Wiedergabegeschwindigkeit: {speed}", { speed: speedLabel })}
            aria-label={t("Wiedergabegeschwindigkeit: {speed}", { speed: speedLabel })}
            onClick={nextSpeed}
            className="h-7 w-11 flex-none rounded-tab text-xs font-medium text-secondary tabular-nums transition-colors duration-(--duration-fast) hover:bg-surface-hover"
          >
            {speedLabel}
          </button>
        </>
      )}
    </span>
  );
}
