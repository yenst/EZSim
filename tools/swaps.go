// Run from the WoWSims module with -tags=with_db. Input is produced by swaps.lua.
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

func check(err error) {
	if err != nil {
		panic(err)
	}
}
func dps(req *proto.RaidSimRequest) float64 {
	result := core.RunRaidSim(req)
	if result.RaidMetrics == nil {
		panic(result.String())
	}
	return result.RaidMetrics.Dps.Avg
}
func main() {
	sim.RegisterAll()
	scanner := bufio.NewScanner(os.Stdin)
	var req proto.RaidSimRequest
	var path string
	var base float64
	iterations := os.Getenv("EZSIM_ITERATIONS")
	for scanner.Scan() {
		parts := strings.Split(scanner.Text(), "\t")
		// A bare request path compares a custom build without replacing gear.
		if len(parts) == 1 {
			data, err := os.ReadFile(parts[0])
			check(err)
			var custom proto.RaidSimRequest
			check(protojson.Unmarshal(data, &custom))
			fmt.Printf("%.6f\n", dps(&custom))
			continue
		}
		if path != parts[4] {
			path = parts[4]
			data, err := os.ReadFile(path)
			check(err)
			check(protojson.Unmarshal(data, &req))
			if iterations != "" {
				n, err := strconv.ParseInt(iterations, 10, 32)
				check(err)
				if n < 1 {
					panic("iterations must be positive")
				}
				req.SimOptions.Iterations = int32(n)
			}
			base = dps(&req)
		}
		slot, err := strconv.Atoi(parts[1])
		check(err)
		id, err := strconv.Atoi(parts[2])
		check(err)
		player := req.Raid.Parties[0].Players[0]
		original := player.Equipment.Items
		items := append([]*proto.ItemSpec{}, original...)
		items[slot-1] = &proto.ItemSpec{Id: int32(id)}
		if slot == 15 && parts[3] == "4" {
			items[15] = &proto.ItemSpec{}
		}
		player.Equipment.Items = items
		fmt.Printf("%s\t%s\t%s\t%f\t%f\n", parts[0], parts[1], parts[2], base, dps(&req))
		player.Equipment.Items = original
	}
	check(scanner.Err())
}
