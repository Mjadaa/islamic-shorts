// One YouTube IFrame player, reused for every clip (loadVideoById), so swiping never rebuilds an iframe.

let apiPromise;
function loadApi() {
  apiPromise ??= new Promise((resolve, reject) => {
    if (window.YT?.Player) return resolve(window.YT);
    window.onYouTubeIframeAPIReady = () => resolve(window.YT);
    const s = document.createElement("script");
    s.src = "https://www.youtube.com/iframe_api";
    s.onerror = () => {
      apiPromise = null;
      reject(new Error("YouTube player failed to load"));
    };
    document.head.append(s);
  });
  return apiPromise;
}

export class Player {
  constructor(el, { onPlaying, onPaused, onEnded, onError, onBlocked }) {
    this.el = el;
    this.handlers = { onPlaying, onPaused, onEnded, onError, onBlocked };
    this.yt = null;
    this.ready = null;
    this.currentId = null;
    this.blockTimer = 0;
  }

  init() {
    this.ready ??= loadApi().then(
      (YT) =>
        new Promise((resolve) => {
          this.YT = YT;
          this.yt = new YT.Player(this.el, {
            width: "100%",
            height: "100%",
            playerVars: {
              autoplay: 1, controls: 0, playsinline: 1, rel: 0, fs: 0,
              iv_load_policy: 3, disablekb: 1, enablejsapi: 1,
              origin: location.origin,
            },
            events: {
              onReady: () => resolve(),
              onStateChange: (e) => this.onState(e.data),
              onError: (e) => this.handlers.onError?.(this.currentId, e.data),
            },
          });
        }),
    );
    return this.ready;
  }

  onState(s) {
    const S = this.YT.PlayerState;
    if (s === S.PLAYING) {
      clearTimeout(this.blockTimer);
      this.handlers.onPlaying?.(this.currentId);
    } else if (s === S.PAUSED) this.handlers.onPaused?.(this.currentId);
    else if (s === S.ENDED) this.handlers.onEnded?.(this.currentId);
  }

  async play(id) {
    await this.init();
    this.currentId = id;
    this.yt.loadVideoById(id);
    // Browsers that block autoplay with sound leave the player unstarted; retry muted.
    clearTimeout(this.blockTimer);
    this.blockTimer = setTimeout(() => {
      if (this.currentId !== id) return;
      const st = this.yt.getPlayerState();
      if (st === this.YT.PlayerState.UNSTARTED || st === this.YT.PlayerState.CUED) {
        this.yt.mute();
        this.yt.playVideo();
        this.handlers.onBlocked?.();
      }
    }, 1800);
  }

  stop() {
    clearTimeout(this.blockTimer);
    this.currentId = null;
    this.yt?.stopVideo?.();
  }

  toggle() {
    if (!this.yt) return;
    const st = this.yt.getPlayerState();
    if (st === this.YT.PlayerState.PLAYING) this.yt.pauseVideo();
    else this.yt.playVideo();
  }

  replay() {
    this.yt?.seekTo(0, true);
    this.yt?.playVideo();
  }

  unmute() {
    this.yt?.unMute();
  }

  progress() {
    if (!this.yt?.getDuration) return 0;
    const d = this.yt.getDuration();
    return d > 0 ? this.yt.getCurrentTime() / d : 0;
  }
}
