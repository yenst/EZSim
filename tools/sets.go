// Run in the pinned WoWSims module with -tags=with_db. Reads tools/sets.py output.
// Use identical equipped stats and seeds for both sides of each bonus comparison.
package main

import (
	"bufio"
	"fmt"
	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"google.golang.org/protobuf/encoding/protojson"
	"os"
	"strconv"
	"strings"
)

func number(s string) int32 {
	v, err := strconv.ParseInt(s, 10, 32)
	if err != nil {
		panic(err)
	}
	return int32(v)
}
func damage(req *proto.RaidSimRequest) float64 {
	result := core.RunRaidSim(req)
	if result.RaidMetrics == nil || result.Error != nil {
		panic(result.String())
	}
	return result.RaidMetrics.Dps.Avg
}
func main() {
	sim.RegisterAll()
	sets := map[int32]*core.ItemSet{}
	for _, s := range core.ItemSets() {
		sets[s.ID] = s
	}
	input := bufio.NewScanner(os.Stdin)
	for input.Scan() {
		p := strings.Split(input.Text(), "\t")
		data, err := os.ReadFile(p[11])
		if err != nil {
			panic(err)
		}
		var req proto.RaidSimRequest
		if err := protojson.Unmarshal(data, &req); err != nil {
			panic(err)
		}
		req.SimOptions.Iterations = 100
		items := req.Raid.Parties[0].Players[0].Equipment.Items
		for i, slot := range []int{1, 3, 5, 7, 9, 10, 6, 8} {
			items[slot-1] = &proto.ItemSpec{Id: number(p[3+i])}
		}
		set, count := sets[number(p[1])], number(p[2])
		if set == nil {
			panic(p[1])
		}
		on := damage(&req)
		off := on
		bonus, defined := set.Bonuses[count]
		if defined {
			// This sequential generator owns the process. Restore the registration before the next row.
			delete(set.Bonuses, count)
			off = damage(&req)
			set.Bonuses[count] = bonus
		}
		fmt.Printf("%s\t%t\t%.6f\t%.6f\n", strings.Join(p[:11], "\t"), defined, on, off)
	}
	if err := input.Err(); err != nil {
		panic(err)
	}
}
