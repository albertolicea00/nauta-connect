package main

import (
	"context"
	"io"
	"net/netip"
	"net/url"
	"regexp"
	"strings"
	"time"
	"unicode"

	"golang.org/x/net/html"
)

const maxPortalPage = 1 << 20

var sessionToken = regexp.MustCompile(`^[A-Za-z0-9_+/=-]{1,256}$`)

func browserSession(source io.Reader, username string) (*session, error) {
	username = strings.TrimSpace(username)
	if username == "" || len(username) > 256 || strings.ContainsFunc(username, unicode.IsControl) {
		return nil, message("user")
	}
	page, err := io.ReadAll(io.LimitReader(source, maxPortalPage+1))
	if err != nil || len(page) > maxPortalPage {
		return nil, message("adopt_page")
	}
	tokens := html.NewTokenizer(strings.NewReader(string(page)))
	var fields url.Values
	for {
		switch tokens.Next() {
		case html.ErrorToken:
			return nil, message("adopt_page")
		case html.StartTagToken, html.SelfClosingTagToken:
			token := tokens.Token()
			attrs := make(map[string]string, len(token.Attr))
			for _, attr := range token.Attr {
				attrs[attr.Key] = attr.Val
			}
			switch token.Data {
			case "form":
				fields = nil
				action := attrs["action"]
				if strings.EqualFold(attrs["method"], "post") &&
					(action == portalOrigin+"/EtecsaQueryServlet" || action == "/EtecsaQueryServlet") {
					fields = url.Values{}
				}
			case "input":
				if fields != nil && strings.EqualFold(attrs["type"], "hidden") {
					fields.Add(attrs["name"], attrs["value"])
				}
			}
		case html.EndTagToken:
			if tokens.Token().Data != "form" || fields == nil {
				continue
			}
			if fields.Get("op") != "getLeftTime" {
				fields = nil
				continue
			}
			for _, name := range []string{"op", "CSRFHW", "ATTRIBUTE_UUID", "wlanuserip"} {
				if len(fields[name]) != 1 {
					return nil, message("adopt_page")
				}
			}
			csrf, token, ip := fields.Get("CSRFHW"), fields.Get("ATTRIBUTE_UUID"), fields.Get("wlanuserip")
			if addr, err := netip.ParseAddr(ip); err != nil || addr.Zone() != "" ||
				!sessionToken.MatchString(csrf) || !sessionToken.MatchString(token) {
				return nil, message("adopt_page")
			}
			return &session{
				Username: username, CSRF: csrf, IP: ip, Token: token,
				Started: time.Now(), Imported: true,
			}, nil
		}
	}
}

func (a application) adopt(ctx context.Context, source io.Reader, username string) error {
	candidate, err := browserSession(source, username)
	if err != nil {
		return err
	}
	return a.store.withLock(ctx, func(current *session) error {
		if current != nil {
			return message("existing")
		}
		left, err := a.portal.remaining(ctx, *candidate)
		if err != nil {
			return err
		}
		if exhausted(left) {
			return message("exhausted")
		}
		return a.store.save(candidate)
	})
}
