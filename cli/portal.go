package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/cookiejar"
	"net/url"
	"regexp"
	"strings"
	"time"
	"unicode"

	"golang.org/x/net/html"
)

const portalOrigin = "https://secure.etecsa.net:8443"

var (
	tokenPattern  = regexp.MustCompile(`(?i)\bATTRIBUTE_UUID=([a-f0-9]+)\b`)
	alertPattern  = regexp.MustCompile(`(?i)alert\s*\(\s*(?:"([^"]*)"|'([^']*)')`)
	logoutPattern = regexp.MustCompile(`(?i)^\s*logoutcallback\(\s*(?:'SUCCESS'|"SUCCESS")\s*\)\s*;?\s*$`)
	timePattern   = regexp.MustCompile(`(?:^|[^0-9:])([0-9]+:[0-5][0-9]:[0-5][0-9])(?:$|[^0-9:])`)
)

type session struct {
	Username string    `json:"username"`
	CSRF     string    `json:"csrf"`
	IP       string    `json:"ip"`
	Token    string    `json:"token"`
	Started  time.Time `json:"started"`
	Imported bool      `json:"imported,omitempty"`
}

type portal struct {
	origin string
	client *http.Client
}

func newPortal(timeout time.Duration) *portal {
	jar, _ := cookiejar.New(nil)
	return &portal{portalOrigin, &http.Client{
		Timeout: timeout,
		Jar:     jar,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			if req.URL.Scheme != "https" || req.URL.Host != "secure.etecsa.net:8443" || len(via) >= 10 {
				return errors.New("portal redirect rejected")
			}
			return nil
		},
	}}
}

func (p *portal) request(ctx context.Context, path string, form url.Values) (string, error) {
	method := http.MethodGet
	var body io.Reader
	if form != nil {
		method = http.MethodPost
		body = strings.NewReader(form.Encode())
	}
	req, err := http.NewRequestWithContext(ctx, method, p.origin+path, body)
	if err != nil {
		return "", err
	}
	req.Header.Set("User-Agent", "NautaConnect-CLI")
	if form != nil {
		req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	}
	res, err := p.client.Do(req)
	if err != nil {
		return "", message("network")
	}
	defer res.Body.Close()
	if res.StatusCode == http.StatusTooManyRequests || res.StatusCode >= 500 {
		return "", message("temporary")
	}
	if res.StatusCode < 200 || res.StatusCode >= 300 {
		return "", message("response")
	}
	data, err := io.ReadAll(io.LimitReader(res.Body, 1<<20))
	if err != nil {
		return "", message("network")
	}
	return string(data), nil
}

func loginInputs(body string) url.Values {
	fields := url.Values{}
	tokens := html.NewTokenizer(strings.NewReader(body))
	for {
		switch tokens.Next() {
		case html.ErrorToken:
			return fields
		case html.StartTagToken, html.SelfClosingTagToken:
			token := tokens.Token()
			if token.Data != "input" {
				continue
			}
			var name, value string
			for _, attr := range token.Attr {
				switch attr.Key {
				case "name":
					name = attr.Val
				case "value":
					value = attr.Val
				}
			}
			switch name {
			case "CSRFHW", "wlanuserip", "loggerId":
				fields.Set(name, value)
			}
		}
	}
}

func (p *portal) login(ctx context.Context, username, password string) (*session, error) {
	page, err := p.request(ctx, "/", nil)
	if err != nil {
		if errors.Is(err, message("network")) || errors.Is(err, message("temporary")) {
			return nil, loginProbeError{err}
		}
		return nil, err
	}
	form := loginInputs(page)
	csrf, ip := form.Get("CSRFHW"), form.Get("wlanuserip")
	if csrf == "" || ip == "" {
		return nil, message("response")
	}
	form.Set("loggerId", form.Get("loggerId")+"+"+username)
	for name, value := range map[string]string{
		"username": username, "password": password, "lang": "es_ES",
		"wlanacname": "", "wlanmac": "", "firsturl": "notFound.jsp", "ssid": "",
		"usertype": "", "gotopage": "/nauta_etecsa/LoginURL/pc_login.jsp",
		"successpage": "/nauta_etecsa/OnlineURL/pc_index.jsp",
	} {
		form.Set(name, value)
	}
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	// Finish an in-flight login so a confirmed session can be saved even on Ctrl+C.
	body, err := p.request(context.WithoutCancel(ctx), "//LoginServlet", form)
	if err != nil {
		return nil, message("login_uncertain")
	}
	if token := tokenPattern.FindStringSubmatch(body); token != nil {
		return &session{Username: username, CSRF: csrf, IP: ip, Token: token[1], Started: time.Now()}, nil
	}
	if alert := alertPattern.FindStringSubmatch(body); alert != nil {
		detail := strings.Map(func(r rune) rune {
			if unicode.IsPrint(r) {
				return r
			}
			return -1
		}, html.UnescapeString(alert[1]+alert[2]))
		return nil, portalRejection{strings.ReplaceAll(detail, password, "[redacted]")}
	}
	return nil, message("login_uncertain")
}

func (s session) fields() url.Values {
	return url.Values{
		"username": {s.Username}, "CSRFHW": {s.CSRF}, "wlanuserip": {s.IP}, "ATTRIBUTE_UUID": {s.Token},
	}
}

func (p *portal) logout(ctx context.Context, s session) error {
	query := s.fields()
	query.Set("remove", "1")
	body, err := p.request(ctx, "/LogoutServlet?"+query.Encode(), nil)
	if err != nil {
		return fmt.Errorf("%w: %w", message("logout_failed"), err)
	}
	if !logoutPattern.MatchString(body) {
		return message("logout_failed")
	}
	return nil
}

func (p *portal) remaining(ctx context.Context, s session) (string, error) {
	form := s.fields()
	form.Set("op", "getLeftTime")
	body, err := p.request(ctx, "/EtecsaQueryServlet", form)
	if err != nil {
		return "", err
	}
	match := timePattern.FindStringSubmatch(body)
	if match == nil {
		return "", message("response")
	}
	return match[1], nil
}

type portalRejection struct{ detail string }

func (e portalRejection) Error() string { return e.detail }
