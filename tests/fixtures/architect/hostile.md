**www<span>&#46;</span>example&#46;com a<span>&#64;</span>example&#46;com · 1&#46; item**

```mermaid
flowchart LR
  b1(["#34;quoted#34; #91;a#93;#40;b#41;<br/>#96;code#96; #36;#8203;#36;#8203;x#36;#8203;#36;#8203; #36;#8203;x#36;#8203;"])
  b2["#96;code#96;<br/>https#58;//example.com"]
  b3[("100#37;#37;#123;init#125;#37;#37;<br/>#34;quoted#34; #91;a#93;#40;b#41;")]
  b4[["#35;35#59; #59; end<br/>#38;lt#59;b#38;gt#59; #58;id#58;"]]
  b5["#38;lt#59;b#38;gt#59;<br/>1. item<br/>(#38;lt#59;b#38;gt#59;)"]:::changed
  b6[("ação ç 注文<br/>fa#58;#8203;fa-car")]
  b7[["fa#58;#8203;fa-car<br/>a#64;example.com"]]
  b8(["end<br/>- _item_"])
  b9["- _item_<br/>end<br/>(#96;code#96;)"]:::removed
  b1 -->|"#34;quoted#34; #91;a#93;#40;b#41;"| b2
  b2 -->|"#96;code#96;"| b3
  b1 -->|"100#37;#37;#123;init#125;#37;#37;"| b4
  b2 -->|"#35;35#59; #59; end"| b5
  b3 -->|"#38;lt#59;b#38;gt#59;"| b6
  b4 -->|"end<br/>(#38;lt#59;b#38;gt#59;)"| b5
  b5 -->|"fa#58;#8203;fa-car"| b6
  b4 -->|"end"| b7
  b5 -->|"- _item_"| b8
  b7 -->|"a#64;example.com"| b8
  b6 -.->|"1. item ?<br/>(#96;code#96;)"| b9
  b2 -->|"#36;#8203;#36;#8203;x#36;#8203;#36;#8203; #36;#8203;x#36;#8203;"| b1
  b7 -->|"#58;id#58;"| b4
  classDef changed stroke:#b45309,stroke-width:4px
  linkStyle 5 stroke:#b45309,stroke-width:4px
  classDef removed stroke:#b91c1c,stroke-width:4px
  linkStyle 10 stroke:#b91c1c,stroke-width:4px
```

- **?** ação ç 注文 → &#45; &#95;item&#95;: &#60;script&#62;alert&#40;1&#41;&#60;&#47;script&#62;

**www<span>&#46;</span>example&#46;com a<span>&#64;</span>example&#46;com · &#45; &#95;item&#95;**

```mermaid
flowchart LR
  b1(["#34;quoted#34; #91;a#93;#40;b#41;<br/>#96;code#96; #36;#8203;#36;#8203;x#36;#8203;#36;#8203; #36;#8203;x#36;#8203;"])
  b2["#96;code#96;<br/>https#58;//example.com"]
  b3[("100#37;#37;#123;init#125;#37;#37;<br/>#34;quoted#34; #91;a#93;#40;b#41;")]
  b4[["#35;35#59; #59; end<br/>#38;lt#59;b#38;gt#59; #58;id#58;"]]
  b5["#38;lt#59;b#38;gt#59;<br/>100#37;#37;#123;init#125;#37;#37;<br/>(#38;lt#59;b#38;gt#59;)"]:::changed
  b6[("ação ç 注文<br/>fa#58;#8203;fa-car")]
  b7[["fa#58;#8203;fa-car<br/>a#64;example.com"]]
  b8(["end<br/>- _item_"])
  b9["1. item<br/>ação ç 注文<br/>(fa#58;#8203;fa-car)"]:::new
  b1 -->|"#34;quoted#34; #91;a#93;#40;b#41;"| b2
  b2 -->|"#96;code#96;"| b3
  b1 -->|"100#37;#37;#123;init#125;#37;#37;"| b4
  b2 -->|"#35;35#59; #59; end"| b5
  b3 -->|"#38;lt#59;b#38;gt#59;"| b6
  b4 -->|"ação ç 注文<br/>(#38;lt#59;b#38;gt#59;)"| b5
  b5 -->|"fa#58;#8203;fa-car"| b6
  b4 -->|"end"| b7
  b5 -->|"- _item_"| b8
  b7 -->|"a#64;example.com"| b8
  b6 -.->|"1. item ?<br/>(fa#58;#8203;fa-car)"| b9
  b2 -->|"#36;#8203;#36;#8203;x#36;#8203;#36;#8203; #36;#8203;x#36;#8203;"| b1
  b7 -->|"#58;id#58;"| b4
  classDef new stroke:#15803d,stroke-width:4px
  linkStyle 10 stroke:#15803d,stroke-width:4px
  classDef changed stroke:#b45309,stroke-width:4px
  linkStyle 5 stroke:#b45309,stroke-width:4px
```

- &#60;script&#62;alert&#40;1&#41;&#60;&#47;script&#62;
- &#34;quoted&#34; &#91;a&#93;&#40;b&#41;
- &#96;code&#96;
- 100&#37;&#37;&#123;init&#125;&#37;&#37;
- &#35;35&#59; &#59; end
- https<span>&#58;</span>&#47;&#47;example&#46;com www<span>&#46;</span>example&#46;com a<span>&#64;</span>example&#46;com
- fa<span>&#58;</span>fa&#45;car
- &#45; &#95;item&#95;
- 1&#46; item
- **?** ação ç 注文 → 1&#46; item: https<span>&#58;</span>&#47;&#47;example&#46;com www<span>&#46;</span>example&#46;com a<span>&#64;</span>example&#46;com

**&#60;script&#62;alert&#40;1&#41;&#60;&#47;script&#62;**

```mermaid
sequenceDiagram
  autonumber
  actor b1 as #34;quoted#34; #91;a#93;#40;b#41;
  participant b2 as #96;code#96;
  participant b3 as 100#37;#37;#123;init#125;#37;#37;
  participant b4 as #35;35#59; #59; end
  participant b5 as #38;lt#59;b#38;gt#59;
  participant b6 as ação ç 注文
  b1->>b2: #60;script#62;alert#40;1#41;#60;/script#62;
  b2->>b3: #34;quoted#34; #91;a#93;#40;b#41;
  b3->>b6: #96;code#96;
  b6->>b5: 100#37;#37;#123;init#125;#37;#37;
  b5->>b4: #35;35#59; #59; end
  b4->>b1: #38;lt#59;b#38;gt#59;
```

**1&#46; item**

```mermaid
sequenceDiagram
  autonumber
  actor b1 as end
  participant b2 as fa#58;#8203;fa-car
  participant b3 as - _item_
  participant b4 as 1. item
  participant b5 as www.example.com a#64;example.com
  b1->>b2: ação ç 注文
  b2->>b3: https#58;//example.com www.example.com a#64;example.com
  b2->>b2: fa#58;#8203;fa-car
  b2->>b5: end
  b5-->>b4: - _item_ ?
  b4-->>b1: 1. item ?
```

- **?** 5: &#96;code&#96;
- **?** 6: &#35;35&#59; &#59; end

**<span>&#36;</span><span>&#36;</span>x<span>&#36;</span><span>&#36;</span> <span>&#36;</span>x<span>&#36;</span> <span>&#58;</span>id<span>&#58;</span>**

```mermaid
sequenceDiagram
  autonumber
  actor b1 as #36;#8203;#36;#8203;x#36;#8203;#36;#8203; #36;#8203;x#36;#8203;
  participant b2 as #58;id#58;
  b1-->>b2: #36;#8203;#36;#8203;x#36;#8203;#36;#8203; #36;#8203;x#36;#8203; ?
  b2-->>b1: #58;id#58; ?
```

- **?** 1: <span>&#58;</span>id<span>&#58;</span>
- **?** 2: <span>&#36;</span><span>&#36;</span>x<span>&#36;</span><span>&#36;</span> <span>&#36;</span>x<span>&#36;</span>
