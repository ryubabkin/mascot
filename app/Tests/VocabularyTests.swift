import Foundation

@MainActor extension SelfTests {
    static func vocabulary(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-vocabulary" else { return }
        var failed = 0
        func check(_ label:String, _ ok:Bool) { if !ok { failed += 1 }; print(ok ? "PASS":"FAIL",label) }
        let now = Date()
        var v = Vocabulary()
        v.terms = (1...1000).map { Vocabulary.Term(word:"Name\($0)",language:"en",scope:"") }
        let prompt = v.prompt("en",scope:"",defaults:[],now:now)
        check("budget",prompt.utf8.count <= 64 && !prompt.isEmpty && prompt.components(separatedBy:", ").count <= 12)
        check("Cyrillic cap",Vocabulary.hints((1...20).map { "Київ\($0)" }).utf8.count <= 64)
        check("12 even when tiny",Vocabulary.hints((1...30).map(String.init)).components(separatedBy:", ").count == 12)
        v.learn = true
        let first = UUID()
        for _ in 0..<3 { v.observe("TestWord TestWord", language:"uk",scope:"A",turn:first,now:now) }
        check("one turn cannot promote",v.active("uk",scope:"A",now:now).isEmpty)
        v.observe("TestWord", language:"uk",scope:"A",turn:UUID(),now:now)
        check("two turns promote in scope only",v.active("uk",scope:"A",now:now).count == 1 && v.active("uk",scope:"B",now:now).isEmpty)
        v.terms += (1...220).map { Vocabulary.Term(word:"candidate\($0)",language:"uk",scope:"A",confirmed:false,lastUse:now) }
        v.prune(now)
        check("pending capped",v.terms.count == 1200)
        v.prune(now.addingTimeInterval(31*86400))
        check("keep confirmed",v.terms.count == 1000)
        for scope in ["A","B"] {
            v.save(.init(word:"Jev",language:"uk",scope:scope,spoken:scope),now:now)
        }
        v.save(.init(word:"JEV",language:"uk",scope:"A",spoken:"Джев"),now:now)
        check("corrections and scopes",v.terms.count == 1002 && v.terms.last?.corrections.count == 1 &&
              v.spoken("Jev Jevon",language:"uk",scope:"A",now:now) == "Джев Jevon" &&
              v.spoken("Jev",language:"uk",scope:"B",now:now) == "B")
        v.demote(v.terms.last!.id, now:now)
        check("wrong hint demoted",v.active("uk",scope:"A",now:now).isEmpty && v.terms.last?.corrections.count == 2)
        v.terms.removeLast()
        check("forget",v.spoken("Jev",language:"uk",scope:"A",now:now) == "Jev")
        print("failures:",failed); exit(failed == 0 ? 0 : 1)
    }
}
