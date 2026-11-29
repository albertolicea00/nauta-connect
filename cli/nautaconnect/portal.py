"""HTTPS transport and response parsing for the Nauta portal."""

import re
import time
from html import unescape
from html.parser import HTMLParser
from http.cookiejar import CookieJar
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, HTTPCookieProcessor, Request, build_opener

BASE_URL = "https://secure.etecsa.net:8443"


class PortalError(Exception):
    pass


class PortalRedirect(HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, msg, headers, newurl):
        target = urlsplit(newurl)
        if (target.scheme, target.netloc) != ("https", "secure.etecsa.net:8443"):
            raise PortalError("response")
        return super().redirect_request(request, fp, code, msg, headers, newurl)


class LoginInputs(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.fields = {}
        self.feed(html)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "input" and attrs.get("name") in {"CSRFHW", "wlanuserip", "loggerId"}:
            self.fields[attrs["name"]] = attrs.get("value") or ""


class Portal:
    def __init__(self, timeout):
        self.timeout = timeout
        self.opener = build_opener(PortalRedirect(), HTTPCookieProcessor(CookieJar()))

    def request(self, path, form=None):
        body = urlencode(form).encode() if form is not None else None
        request = Request(BASE_URL + path, data=body, headers={"User-Agent": "NautaConnect-CLI"})
        with self.opener.open(request, timeout=self.timeout) as reply:
            return reply.read(1_048_576).decode(reply.headers.get_content_charset() or "utf-8", "replace")

    def login(self, username, password):
        fields = LoginInputs(self.request("/")).fields
        if not fields.get("CSRFHW") or not fields.get("wlanuserip"):
            raise PortalError("response")
        body = self.request("//LoginServlet", {
            **fields, "username": username, "password": password,
            "wlanacname": "", "wlanmac": "", "firsturl": "notFound.jsp",
            "ssid": "", "usertype": "", "gotopage": "/nauta_etecsa/LoginURL/pc_login.jsp",
            "successpage": "/nauta_etecsa/OnlineURL/pc_index.jsp",
            "loggerId": fields.get("loggerId", "") + "+" + username,
            "lang": "es_ES",
        })
        token = re.search(r"\bATTRIBUTE_UUID=([a-f0-9]+)(?![\w-])", unescape(body), re.I)
        if token:
            return {
                "username": username, "CSRFHW": fields["CSRFHW"], "wlanuserip": fields["wlanuserip"],
                "ATTRIBUTE_UUID": token[1], "started": time.time(),
            }
        alert = re.search(r"""alert\s*\(\s*(['"])(.*?)\1""", body, re.I)
        detail = "".join(char for char in unescape(alert[2]) if char.isprintable()) if alert else ""
        if password:
            detail = detail.replace(password, "[redacted]")
        raise PortalError("login_failed", detail[:240])

    @staticmethod
    def session_fields(session):
        return {key: session[key] for key in ("username", "CSRFHW", "wlanuserip", "ATTRIBUTE_UUID")}

    def logout(self, session):
        query = urlencode({**self.session_fields(session), "remove": "1"})
        body = self.request("/LogoutServlet?" + query)
        if not re.search(r"""^\s*logoutcallback\(\s*(['"])SUCCESS\1\s*\)\s*;?\s*$""", body, re.I):
            raise PortalError("logout_failed")

    def remaining(self, session):
        form = {**self.session_fields(session), "op": "getLeftTime"}
        body = self.request("/EtecsaQueryServlet", form)
        match = re.search(r"(?<![\d:])(\d+:[0-5]\d:[0-5]\d)(?![\d:])", body)
        if not match:
            raise PortalError("response")
        return match[1]
