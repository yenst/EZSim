// Run in the WoWSims module with -tags=with_db. See README for regeneration.
package main

import (
	"fmt"
	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"sort"
)

func main() {
	sim.RegisterAll()
	var rows []string
	for _, s := range core.ItemSets() {
		for n := range s.Bonuses {
			rows = append(rows, fmt.Sprintf("set\t%d\t%d", s.ID, n))
		}
	}
	var kind string
	var id int32
	for {
		if _, err := fmt.Scan(&kind, &id); err != nil {
			break
		}
		if kind == "item" && core.HasItemEffect(id) || kind == "enchant" && core.HasEnchantEffect(id) {
			rows = append(rows, fmt.Sprintf("%s\t%d", kind, id))
		}
	}
	sort.Strings(rows)
	for _, line := range rows {
		fmt.Println(line)
	}
}
