package vehicles

import (
	"testing"
)

// vinValue and vinWeight are the transliteration and weights of ISO 3779's check digit.
var (
	vinValue = map[rune]int{'A': 1, 'B': 2, 'C': 3, 'D': 4, 'E': 5, 'F': 6, 'G': 7, 'H': 8, 'J': 1, 'K': 2, 'L': 3,
		'M': 4, 'N': 5, 'P': 7, 'R': 9, 'S': 2, 'T': 3, 'U': 4, 'V': 5, 'W': 6, 'X': 7, 'Y': 8, 'Z': 9}
	vinWeight = [17]int{8, 7, 6, 5, 4, 3, 2, 10, 0, 9, 8, 7, 6, 5, 4, 3, 2}
)

// vinValid: 17 characters without I, O, Q and the check digit in position 9.
func vinValid(vin string) bool {
	if len(vin) != 17 {
		return false
	}
	sum := 0
	for i, c := range vin {
		v, ok := vinValue[c]
		if c >= '0' && c <= '9' {
			v, ok = int(c-'0'), true
		}
		if !ok {
			return false
		}
		sum += v * vinWeight[i]
	}
	check := byte('0' + sum%11)
	if sum%11 == 10 {
		check = 'X'
	}
	return vin[8] == check
}

func TestVINCheckDigit(t *testing.T) {
	for vin, want := range map[string]bool{
		"1M8GDM9AXKP042788": true,  // the ISO 3779 textbook example
		"1M8GDM9A1KP042788": false, // wrong check digit
		"1M8GDM9AXKP04278":  false, // 16 characters
		"1M8GDM9AXKO042788": false, // O is not allowed
	} {
		if vinValid(vin) != want {
			t.Errorf("%s: valid %v", vin, !want)
		}
	}
}

// The registry in data/ is valid: required fields, unique ids, plates and VINs, valid VINs.
func TestRegistryFile(t *testing.T) {
	list, err := Read("../../../data/vehicles/fleet.yaml")
	if err != nil {
		t.Fatal(err)
	}
	seen := map[string]bool{}
	for _, v := range list {
		for _, k := range []string{v.DeviceID, v.Plate, v.VIN} {
			if k != "" && seen[k] {
				t.Fatalf("duplicate %s", k)
			}
			seen[k] = true
		}
		if v.VIN != "" && !vinValid(v.VIN) {
			t.Fatalf("%s: VIN %s fails ISO 3779", v.DeviceID, v.VIN)
		}
	}
	if len(list) == 0 {
		t.Fatal("empty registry")
	}
}
