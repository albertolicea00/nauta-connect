package main

import (
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path"
	"slices"
	"strings"
)

type language string

const english language = "en"

//go:embed locales/*.json
var localeFiles embed.FS

var catalogs, availableLanguages = loadLocales()

func loadLocales() (map[language]map[message]string, []string) {
	files, err := fs.Glob(localeFiles, "locales/*.json")
	if err != nil {
		panic(err)
	}
	result := make(map[language]map[message]string, len(files))
	languages := make([]string, 0, len(files))
	for _, file := range files {
		data, err := localeFiles.ReadFile(file)
		if err != nil {
			panic(err)
		}
		var catalog map[message]string
		if err := json.Unmarshal(data, &catalog); err != nil {
			panic(fmt.Errorf("%s: %w", file, err))
		}
		code := strings.TrimSuffix(path.Base(file), ".json")
		result[language(code)] = catalog
		languages = append(languages, code)
	}
	slices.Sort(languages)
	return result, languages
}

func defaultLanguage() language {
	for _, name := range []string{"NAUTA_LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"} {
		if value := os.Getenv(name); value != "" {
			return matchLocale(value)
		}
	}
	return english
}

func matchLocale(value string) language {
	code := strings.FieldsFunc(value, func(r rune) bool { return r == '.' || r == '@' })
	if len(code) == 0 {
		return english
	}
	candidate := strings.ReplaceAll(strings.ToLower(code[0]), "_", "-")
	for {
		if _, ok := catalogs[language(candidate)]; ok {
			return language(candidate)
		}
		separator := strings.LastIndexByte(candidate, '-')
		if separator < 0 {
			return english
		}
		candidate = candidate[:separator]
	}
}

func (l language) text(key message) string {
	if text := catalogs[l][key]; text != "" {
		return text
	}
	if text := catalogs[english][key]; text != "" {
		return text
	}
	return string(key)
}
func (l language) errorText(err error) string {
	var rejection portalRejection
	var key message
	switch {
	case errors.As(err, &rejection):
		return strings.TrimSpace(l.text("login_failed") + " " + rejection.detail)
	case errors.As(err, &key):
		return l.text(key)
	default:
		return err.Error()
	}
}

func (l language) writeError(err error) {
	fmt.Fprintln(os.Stderr, l.errorText(err))
}
