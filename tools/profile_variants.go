// Run by profile_variants.py inside the pinned module. Use Forever's own
// SIML loaders and save the exact request and result for profiles.py.
package main

import (
	"encoding/json"
	"log"
	"os"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"google.golang.org/protobuf/encoding/protojson"
	pb "google.golang.org/protobuf/proto"
)

func save(path string, value pb.Message) {
	data, err := protojson.Marshal(value)
	if err != nil {
		log.Fatalf("%s: %v", path, err)
	}
	if err := os.WriteFile(path, data, 0600); err != nil {
		log.Fatal(err)
	}
}

func main() {
	const dir = "ui/specs/hunter/dps/"
	var jobs []struct {
		Path, APL string
		MeleeGear bool
		Request   json.RawMessage
	}
	if err := json.NewDecoder(os.Stdin).Decode(&jobs); err != nil {
		log.Fatal(err)
	}
	sim.RegisterAll()
	for _, job := range jobs {
		var req proto.RaidSimRequest
		if err := protojson.Unmarshal(job.Request, &req); err != nil {
			log.Fatalf("%s: %v", job.Path, err)
		}
		player := req.Raid.Parties[0].Players[0]
		if job.APL != "" {
			player.Rotation = core.GetAplRotation(dir+"apls", job.APL).Rotation
			if len(player.Rotation.GetPriorityList()) == 0 {
				log.Fatalf("Missing or empty Hunter APL %s", job.APL)
			}
		}
		if job.MeleeGear {
			player.Equipment = core.GetGearSet(dir+"gear_sets", "prebis_melee").GearSet
			if len(player.Equipment.GetItems()) != 17 {
				log.Fatal("Check the 17 slots in Hunter prebis_melee gear")
			}
		}
		save(job.Path+".request.json", &req)
		result := core.RunRaidSim(&req)
		if result.Error != nil || result.RaidMetrics.GetDps().GetAvg() <= 0 {
			log.Fatalf("Go simulation failed for %s: %v", job.Path, result.Error)
		}
		save(job.Path+".result.json", result)
	}
}
