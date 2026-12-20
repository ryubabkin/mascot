import Foundation

extension SelfTests {
    static func storage(_ args:[String]) {
        guard args.count == 2, args[1] == "--selftest-storage" else { return }
        let fm = FileManager.default
        let root = Setup.userFolder.appendingPathComponent(UUID().uuidString)
        let p = Profile(root)
        var errors = 0
        func check(_ name:String,_ ok:Bool) { print(ok ? "PASS" : "FAIL",name); if !ok { errors += 1 } }
        do {
            defer { try? fm.removeItem(at:root) }
            let sample = Data("mine".utf8)
            let old = ["config.json","notes.md","character-overrides/kit.character.md","characters/kit/character.md","made-worn/kit/cap.js","sketchbook/kit.json","voices/model","facts.json"]
            for name in old {
                let url = root.appendingPathComponent(name)
                try p.directory(url.deletingLastPathComponent()); try sample.write(to:url)
            }
            do { try p.prepare(interruptAfter:3); check("simulated interruption",false) } catch {}
            check("migration failure puts the originals back", !p.exists(p.marker) && old.allSatisfy { (try? Data(contentsOf:root.appendingPathComponent($0))) == sample })
            try p.prepare(); try p.prepare()
            let moved = ["Configuration/config.json","Personal/Memory/notes.md","Personal/Library/kit/Preferences.md","Personal/Characters/kit/character.md","Personal/Library/kit/Costumes/cap.js","Personal/Library/kit/Scenes.json","Models/voices/model","State/facts.json"]
            check("migration and repeated launch preserve each file", moved.allSatisfy { (try? Data(contentsOf:root.appendingPathComponent($0))) == sample })
            let archive = root.appendingPathComponent("share.zip")
            try CharacterShare.write("octopus", to: archive, includeOriginal: true)
            let zipped = try Data(contentsOf:archive)
            check("Settings writes a character ZIP", zipped.starts(with:[0x50,0x4b,3,4]) && zipped.range(of:Data("octopus-shared.buddy/character.md".utf8)) != nil)
            let exported = try p.export(to:p.backups)
            let other = Data("later".utf8)
            try other.write(to:p.file("notes.md"))
            try other.write(to:p.file("character-overrides","kit"))
            try p.stage(exported,selection:.character("kit"))
            try p.prepare()
            check("a character restore leaves newer memory alone", (try? Data(contentsOf:p.file("notes.md"))) == other && (try? Data(contentsOf:p.file("character-overrides","kit"))) == sample)
            try other.write(to:p.file("character-overrides","kit"))
            try p.stage(exported,selection:.memory); try p.prepare()
            check("memory restore leaves character preferences alone", (try? Data(contentsOf:p.file("notes.md"))) == sample && (try? Data(contentsOf:p.file("character-overrides","kit"))) == other)
            try other.write(to:p.file("notes.md"))
            try p.stage(exported,selection:.preferences("kit")); try p.prepare()
            check("preference restore leaves memory alone", (try? Data(contentsOf:p.file("notes.md"))) == other && (try? Data(contentsOf:p.file("character-overrides","kit"))) == sample)
            try p.stage(exported); try p.prepare(); try p.prepare()
            check("a whole profile restores exactly once", !p.exists(p.pending) && (try? Data(contentsOf:p.file("notes.md"))) == sample)
            try other.write(to:exported.appendingPathComponent("Personal/Memory/notes.md"))
            do { try p.stage(exported); check("reject damaged profile",false) }
            catch { check("tampering cannot touch the profile", !p.exists(p.pending) && (try? Data(contentsOf:p.file("notes.md"))) == sample) }
            let watch = DirectoryChanges(p.personal), now = Date()
            check("unchanged directories skip polls and reconcile later",watch.changed(now:now) && !watch.changed(now:now) && watch.changed(now:now.addingTimeInterval(61)))
            let cache = FilmCache(folder:root.appendingPathComponent("cache"))
            let file = FilmCache.inApp!.appendingPathComponent("octopus_idle.json")
            let raw = try JSONSerialization.jsonObject(with:Data(contentsOf:file))
            let stamp = String(repeating:"a",count:64)
            let data = try JSONSerialization.data(withJSONObject:["type":"film","film":raw,"source":stamp])
            cache.persist(data,forKey:"octopus/idle")
            FilmCache.io.sync {}
            let hit = cache.cached("octopus/idle")
            check("compressed frames round trip losslessly with source",hit?.0 == Film(raw) && hit?.1 == stamp && (hit?.0.memoryCost ?? 0) > 0)
            let packet = cache.folder!.appendingPathComponent("octopus_idle.film")
            try sample.write(to:packet)
            check("damaged cache treated as a miss",cache.cached("octopus/idle") == nil)
            try FilmCache.trim(cache.folder!,limit:0)
            check("cache clear leaves personal files intact",!p.exists(packet) && p.exists(p.file("notes.md")))
        } catch { print("FAIL",error); errors += 1 }
        exit(errors == 0 ? 0 : 1)
    }
}
