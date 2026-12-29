extends RefCounted
## 친구를 부르는 링크. 공용 서버는 주소 없이 "…/fps1/?join"이면 되고(launch_args.gd), 다른 서버는 주소를 붙인다.
## 휴대폰에서는 브라우저의 보내기 화면(메신저를 고르는 창)을 바로 열고, 안 되면 복사한다.

const Protocol := preload("res://game/net/net_protocol.gd")
const Settings := preload("res://game/core/settings.gd")
const COPIED := "Link copied. Whoever opens it joins the same server."
const SENT := "Pick who gets the link. Whoever opens it joins the same server."


static func link(page: String, address: String) -> String:
	if address in ["", Protocol.PUBLIC_SERVER]:
		return page + "?join"
	return "%s?connect=%s" % [page, address.uri_encode()]


## 웹 페이지에서만 링크가 있다(내려받은 게임에는 열어 줄 주소가 없다).
static func possible() -> bool:
	return OS.has_feature("web")


## 링크를 보내거나 복사하고, 보여 줄 글을 돌려준다. 누른 그 순간에 불러야 브라우저가 허락한다.
static func send(address := "") -> String:
	var page := str(JavaScriptBridge.eval("location.origin + location.pathname", true))
	var url := link(page, address)
	if Settings.touch_enabled():
		var script := "(function(u){if(!navigator.share)return '';" \
			+ "navigator.share({title:'IRONYARD',url:u}).catch(function(e){" \
			+ "if(e.name!='AbortError'&&navigator.clipboard)navigator.clipboard.writeText(u)});" \
			+ "return 'yes'})(%s)" % JSON.stringify(url)
		if str(JavaScriptBridge.eval(script, true)) == "yes":
			return SENT
	DisplayServer.clipboard_set(url)
	return COPIED
