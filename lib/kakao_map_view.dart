import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'theme.dart';
import 'widgets.dart';

/// Kakao 지도 (Kakao Maps JavaScript API를 WebView 안에서 띄운다)
///
/// - 실제 지도 앱과 같은 카카오맵 지도·건물 이름·가게 정보가 보인다.
/// - 반경 원은 실제 미터 단위로 그리고, 원 전체가 화면에 들어오도록 확대 수준을 맞춘다.
/// - 키가 없거나 지도를 불러오지 못하면 [fallback]을 대신 보여 준다.
///
/// 필요한 설정 (Kakao Developers 콘솔):
///   1) JavaScript 키 → 빌드할 때 --dart-define=KAKAO_JS_KEY=...
///   2) JavaScript 키의 도메인에 http://localhost 등록 (WebView의 출처로 쓴다)
class KakaoMapView extends StatefulWidget {
  final double lat;
  final double lng;
  final int radius;

  /// true: 끌고 확대할 수 있는 지도 (위치 고르기) / false: 보기 전용 미리보기
  final bool interactive;

  /// 지도가 멈출 때마다 가운데 좌표를 알려 준다 (interactive일 때)
  final void Function(double lat, double lng, bool byUser)? onIdle;

  /// 지도를 쓸 수 없을 때 보여 줄 위젯
  final Widget fallback;

  final KakaoMapController? controller;

  const KakaoMapView({
    super.key,
    required this.lat,
    required this.lng,
    required this.radius,
    required this.fallback,
    this.interactive = false,
    this.onIdle,
    this.controller,
  });

  static const jsKey = String.fromEnvironment('KAKAO_JS_KEY');
  static bool get available => jsKey.isNotEmpty;

  @override
  State<KakaoMapView> createState() => _KakaoMapViewState();
}

/// 바깥에서 지도를 움직일 때 쓴다 (검색 결과로 이동, 현재 위치로 이동)
class KakaoMapController {
  _KakaoMapViewState? _state;
  Future<void> moveTo(double lat, double lng) async =>
      _state?._run('window.moveTo($lat,$lng)');
}

class _KakaoMapViewState extends State<KakaoMapView> {
  WebViewController? _web;
  bool _ready = false;
  bool _failed = !KakaoMapView.available;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    if (!_failed) _load();
  }

  void _load() {
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.surface)
      ..addJavaScriptChannel(
        'Flutter',
        onMessageReceived: (m) => _onMessage(m.message),
      )
      // 지도 페이지의 콘솔 출력을 logcat(flutter 태그)으로 내보낸다 — 키·도메인 문제 진단용
      ..setOnConsoleMessage(
        (m) => debugPrint('KakaoMap console [${m.level.name}] ${m.message}'),
      );
    // 출처를 https로 둬야 SDK가 "//t1.daumcdn.net/..." 처럼 프로토콜 없이 부르는 하위 스크립트·지도 타일도
    // https로 받는다. http로 두면 Android 9+의 평문(HTTP) 차단에 걸려 kakao.maps.load가 끝나지 않는다.
    // (Kakao 콘솔에는 http://localhost로 등록해도 호스트가 같아서 통과한다)
    c.loadHtmlString(_html(), baseUrl: 'https://localhost');
    _web = c;
    // 키·도메인 설정이 잘못되면 SDK가 조용히 실패하므로 일정 시간 안에 준비 신호가 없으면 대체 화면으로 바꾼다
    _timeout = Timer(const Duration(seconds: 10), () {
      if (mounted && !_ready) setState(() => _failed = true);
    });
  }

  void _onMessage(String raw) {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    switch (m['type']) {
      case 'ready':
        _timeout?.cancel();
        if (mounted) setState(() => _ready = true);
      case 'idle':
        widget.onIdle?.call(
          (m['lat'] as num).toDouble(),
          (m['lng'] as num).toDouble(),
          m['user'] == true,
        );
      case 'error':
        debugPrint('KakaoMap error: ${m['message']}');
        if (mounted && !_ready) setState(() => _failed = true);
    }
  }

  Future<void> _run(String js) async {
    if (_ready) await _web?.runJavaScript(js);
  }

  @override
  void didUpdateWidget(KakaoMapView old) {
    super.didUpdateWidget(old);
    widget.controller?._state = this;
    if (old.radius != widget.radius) _run('window.setRadius(${widget.radius})');
    // 보기 전용 지도는 바깥에서 위치가 바뀌면 따라 움직인다
    if (!widget.interactive &&
        (old.lat != widget.lat || old.lng != widget.lng)) {
      _run('window.moveTo(${widget.lat},${widget.lng})');
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    if (widget.controller?._state == this) widget.controller?._state = null;
    super.dispose();
  }

  String _html() {
    final i = widget.interactive;
    return '''
<!doctype html><html><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<style>html,body,#map{margin:0;padding:0;width:100%;height:100%;background:#fff}</style>
</head><body><div id="map"></div>
<script>
function post(o){ try{ Flutter.postMessage(JSON.stringify(o)); }catch(e){ console.log('kmap: post failed ' + e); } }
window.onerror=function(msg){ post({type:'error',message:String(msg)}); };
</script>
<script src="https://dapi.kakao.com/v2/maps/sdk.js?appkey=${KakaoMapView.jsKey}&autoload=false"
  onerror="post({type:'error',message:'sdk load failed'})"></script>
<script>
// 지도 영역이 실제 크기를 가진 뒤에 지도를 만든다.
// WebView는 화면에 배치되는 동안 0×0 → 실제 크기로 몇 번 바뀌는데, 크기가 0일 때 지도를 만들고
// "원 전체가 보이게" 맞추면 가장 넓은 단계(시 전체)로 축소되고, 이후 크기 변화에 중심이 어긋나 떨려 보인다.
function whenSized(cb){
  (function check(){
    var el=document.getElementById('map');
    if(el.clientWidth>0 && el.clientHeight>0){ cb(); } else { requestAnimationFrame(check); }
  })();
}
kakao.maps.load(function(){ whenSized(init); });

function init(){
  var interactive=$i;
  var target=new kakao.maps.LatLng(${widget.lat},${widget.lng}); // 보여 줘야 할 장소 중심
  var userMoved=false; // 사용자가 지도를 직접 움직였는지 (위치 고르기 모드)
  var el=document.getElementById('map');
  console.log('kmap init size '+el.clientWidth+'x'+el.clientHeight);
  var map=new kakao.maps.Map(el,{
    center:target, level:3, draggable:interactive, scrollwheel:interactive, disableDoubleClickZoom:!interactive
  });
  map.setZoomable(interactive);
  // 미리보기에서는 왼쪽 아래에 주소 칩이 있으므로 Kakao 로고(표시 의무)를 오른쪽 아래로 옮긴다
  if(!interactive){ map.setCopyrightPosition(kakao.maps.CopyrightPosition.BOTTOMRIGHT, true); }
  var circle=new kakao.maps.Circle({
    center:target, radius:${widget.radius},
    strokeWeight:1.5, strokeColor:'#2F5BEA', strokeOpacity:interactive?1:0.6,
    fillColor:'#2F5BEA', fillOpacity:0.12
  });
  circle.setMap(map);
  // 중심점 (디자인의 Center: 16px 파란 점 + 3px 흰 테두리)
  var dot=new kakao.maps.CustomOverlay({position:target, xAnchor:0.5, yAnchor:0.5, zIndex:3,
    content:'<div style="width:16px;height:16px;border-radius:50%;background:#2F5BEA;border:3px solid #fff;box-shadow:0 1px 4px rgba(0,0,0,.25)"></div>'});
  dot.setMap(map);

  // 장소 중심으로 원·점을 옮기고, 원 전체가 보이도록 확대 수준을 맞춘다 (미리보기는 위쪽 버튼·아래쪽 주소 칩만큼 여유)
  function showTarget(){
    circle.setPosition(target); dot.setPosition(target);
    map.setBounds(circle.getBounds(), interactive?24:52, 24, interactive?24:48, 24);
  }
  showTarget();

  if(interactive){
    // 끄는 대로 원과 점이 가운데를 따라온다
    kakao.maps.event.addListener(map,'center_changed',function(){
      var p=map.getCenter(); circle.setPosition(p); dot.setPosition(p);
    });
    kakao.maps.event.addListener(map,'dragstart',function(){ userMoved=true; });
    kakao.maps.event.addListener(map,'zoom_start',function(){ userMoved=true; });
  }
  kakao.maps.event.addListener(map,'idle',function(){
    var p=map.getCenter(); post({type:'idle',lat:p.getLat(),lng:p.getLng(),user:userMoved});
  });

  // 크기가 바뀌면 지도에 알려 주고(relayout), 중심을 다시 맞춘다
  var resizeTimer=null, lastW=el.clientWidth, lastH=el.clientHeight;
  window.addEventListener('resize',function(){
    clearTimeout(resizeTimer);
    resizeTimer=setTimeout(function(){
      if(el.clientWidth===0 || el.clientHeight===0) return;
      // 크기가 실제로 바뀌지 않았으면 아무것도 하지 않는다 (같은 크기로 resize 이벤트가 반복될 수 있다)
      if(el.clientWidth===lastW && el.clientHeight===lastH) return;
      lastW=el.clientWidth; lastH=el.clientHeight;
      console.log('kmap resize '+el.clientWidth+'x'+el.clientHeight);
      var keep=map.getCenter();
      map.relayout();
      if(interactive && userMoved){ map.setCenter(keep); } else { showTarget(); }
    },120);
  });

  window.moveTo=function(lat,lng){ target=new kakao.maps.LatLng(lat,lng); userMoved=false; map.setCenter(target); showTarget(); };
  window.setRadius=function(r){
    circle.setRadius(r);
    if(interactive && userMoved){ map.setBounds(circle.getBounds(),24,24,24,24); } else { showTarget(); }
  };
  post({type:'ready'});
}
</script></body></html>''';
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || _web == null) return widget.fallback;
    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(
          controller: _web!,
          // 지도 끌기가 바깥 스크롤에 빼앗기지 않도록 모든 제스처를 지도에 준다
          gestureRecognizers: widget.interactive
              ? {
                  Factory<OneSequenceGestureRecognizer>(
                    () => EagerGestureRecognizer(),
                  ),
                }
              : const {},
        ),
        if (!_ready)
          const ColoredBox(
            color: AppColors.surface,
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          ),
      ],
    );
  }
}

/// 장소 설정·새 장소 화면의 "감지 반경" 지도 카드.
/// Kakao 지도를 쓸 수 있으면 실제 지도로, 아니면 디자인의 추상 미리보기(RadiusPreview)로 보여 준다.
class PlaceMapPreview extends StatelessWidget {
  final double? lat;
  final double? lng;
  final int radius;
  final String? address;
  final double height;
  final bool outlined;
  final VoidCallback? onTap;

  const PlaceMapPreview({
    super.key,
    required this.lat,
    required this.lng,
    required this.radius,
    this.address,
    this.height = 200,
    this.outlined = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final abstract = GestureDetector(
      onTap: onTap,
      child: RadiusPreview(
        radius: radius,
        height: height,
        address: address,
        outlined: outlined,
      ),
    );
    if (lat == null || lng == null || !KakaoMapView.available) return abstract;
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: KakaoMapView(
              lat: lat!,
              lng: lng!,
              radius: radius,
              fallback: abstract,
            ),
          ),
          // 보기 전용: 지도 위 탭은 모두 위치 고르기로 연결
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
            ),
          ),
          if (address != null && address!.isNotEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      address!,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.w(
                        12,
                        AppText.medium,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
