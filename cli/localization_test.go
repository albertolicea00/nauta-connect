package main

import "testing"

func TestRegionalLocaleUsesAvailableCatalog(t *testing.T) {
	for input, want := range map[string]language{
		"es_CU.UTF-8": "es",
		"ES-ES":       "es",
		"en_US":       "en",
		"C":           "en",
		"unknown":     "en",
	} {
		if got := matchLocale(input); got != want {
			t.Errorf("matchLocale(%q) = %q; want %q", input, got, want)
		}
	}
	if language("es").text("inactive") != "No hay una sesión guardada." ||
		language("unknown").text("inactive") != english.text("inactive") {
		t.Fatal("expected localized text and English fallback")
	}
}
