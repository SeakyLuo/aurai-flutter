part of 'camera_call_page.dart';

extension _CallBar on _CallState {
  Widget callPortrait(double size) {
    final tiger = call?.tiger;
    if (tiger == null) return MemberAvatar(sender: contact.sender, size: size);
    return TigerPortrait(
      tiger: tiger,
      color: contact.sender.avatarColor,
      size: size,
    );
  }

  Widget callStatus(double size, {bool mini = false}) {
    final text = Text(
      started == null ? '正在呼叫…' : elapsed,
      style: TextStyle(
        color: Colors.white,
        fontSize: size,
        fontWeight: FontWeight.w600,
        height: mini ? 1.25 : null,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
      ),
      textScaler: mini ? TextScaler.noScaling : null,
    );
    if (started != null) return text;
    return TextShimmer(
      base: Colors.white54,
      highlight: Colors.white,
      child: text,
    );
  }

  Widget voicePreview() => FittedBox(
    fit: BoxFit.contain,
    child: SizedBox(
      width: 108,
      height: 153,
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            callPortrait(52),
            const SizedBox(height: 8),
            callStatus(16, mini: true),
          ],
        ),
      ),
    ),
  );

  Widget controls(bool compact, bool flip) {
    final sender = contact.sender;
    final video = videoActive;
    final size = compact ? 52.0 : 76.0;
    return Stack(
      children: [
        Positioned(
          top: 8,
          left: 16,
          child: controlFade(
            GlassSurface(
              dark: true,
              child: RoundAction(
                icon: Icons.close_fullscreen,
                label: '收起',
                iconWidget: const CallGlyph(
                  CallSymbol.collapse,
                  color: Colors.white,
                ),
                onPressed: minimize,
              ),
            ),
          ),
        ),
        if (!video || flip)
          Positioned(
            top: 8,
            right: 16,
            child: controlFade(
              GlassSurface(
                dark: true,
                child: Material(
                  shape: const CircleBorder(),
                  color: !video && speaker ? Colors.white : Colors.transparent,
                  child: RoundAction(
                    icon: video ? Icons.flip_camera_android : Icons.volume_up,
                    label: video
                        ? '翻转'
                        : speaker
                        ? '关闭扬声器'
                        : '开启扬声器',
                    iconWidget: CallGlyph(
                      video
                          ? CallSymbol.flip
                          : speaker
                          ? CallSymbol.speaker
                          : CallSymbol.speakerOff,
                      color: !video && speaker ? Colors.black : Colors.white,
                    ),
                    onPressed: switching || routing
                        ? null
                        : video
                        ? () => lens(flip: true)
                        : () => sound(!speaker),
                  ),
                ),
              ),
            ),
          ),
        Column(
          children: [
            const SizedBox(height: 10),
            if (!video && !compact) ...[
              callPortrait(call?.tiger == null ? 64 : 116),
              const SizedBox(height: 8),
            ],
            controlFade(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 105),
                child: Text(
                  sender.displayName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              persistent: !video,
            ),
            SizedBox(height: compact || video ? 4 : 42),
            controlFade(
              callStatus(compact || video ? 16 : 24),
              persistent: !video,
            ),
            const Spacer(),
            controlFade(
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  button(
                    CallSymbol.muted,
                    muted ? '取消静音' : '静音',
                    started == null ? null : toggleMute,
                    selected: muted,
                    diameter: size,
                  ),
                  button(
                    CallSymbol.end,
                    '挂断',
                    leaveCall,
                    fill: const Color(0xffee0924),
                    diameter: size,
                  ),
                  button(
                    video ? CallSymbol.video : CallSymbol.off,
                    video ? '关闭摄像头' : '开启摄像头',
                    switching ||
                            routing ||
                            (call is LiveCall && started == null)
                        ? null
                        : () => lens(),
                    selected: video,
                    diameter: size,
                  ),
                ],
              ),
            ),
            SizedBox(height: compact ? 10 : 32),
          ],
        ),
      ],
    );
  }
}
