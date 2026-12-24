**Order e&#45;mails · Today**

```mermaid
flowchart LR
  b1(["Customer<br/>buys and reads the e-mail"])
  b2["Site<br/>shows the products"]
  b3["Order service<br/>saves the order and waits for the e-mail<br/>(changed)"]:::changed
  b4[("Database<br/>orders and customers")]
  b5["Mail helper<br/>writes and sends, one try<br/>(removed)"]:::removed
  b6[["E-mail company"]]
  b1 -->|"confirms the order"| b2
  b2 -->|"sends the cart and waits<br/>(changed)"| b3
  b3 -->|"saves the order"| b4
  b3 -->|"asks for the e-mail<br/>(removed)"| b5
  b5 -->|"sends<br/>(removed)"| b6
  b6 -.->|"reports errors ?"| b3
  classDef changed stroke:#b45309,stroke-width:4px
  linkStyle 1 stroke:#b45309,stroke-width:4px
  classDef removed stroke:#b91c1c,stroke-width:4px
  linkStyle 3,4 stroke:#b91c1c,stroke-width:4px
```

- **?** E&#45;mail company → Order service: The address that receives these reports was not found in the code&#46;

**Order e&#45;mails · After the change**

```mermaid
flowchart LR
  b1(["Customer<br/>buys and reads the e-mail"])
  b2["Site<br/>shows the products"]
  b3["Order service<br/>saves the order and answers at once<br/>(changed)"]:::changed
  b4[("Database<br/>orders and customers")]
  b5[("E-mail queue<br/>keeps each message until it is sent<br/>(new)")]:::new
  b6["E-mail worker<br/>sends, and tries again<br/>(new)"]:::new
  b7[["E-mail company"]]
  b1 -->|"confirms the order"| b2
  b2 -->|"sends the cart<br/>(changed)"| b3
  b3 -->|"saves the order"| b4
  b3 -->|"adds a message<br/>(new)"| b5
  b5 -->|"gives the next message<br/>(new)"| b6
  b6 -->|"sends<br/>(new)"| b7
  b7 -.->|"reports errors ?"| b3
  classDef new stroke:#15803d,stroke-width:4px
  linkStyle 3,4,5 stroke:#15803d,stroke-width:4px
  classDef changed stroke:#b45309,stroke-width:4px
  linkStyle 1 stroke:#b45309,stroke-width:4px
```

- An order no longer fails when the e&#45;mail company does not answer&#46;
- The worker tries for 24 hours&#46; After that, the message stays in the queue with its error&#46;
- **?** E&#45;mail company → Order service: The address that receives these reports was not found in the code&#46;

**From the order to the e&#45;mail**

```mermaid
sequenceDiagram
  autonumber
  actor b1 as Customer
  participant b2 as Site
  participant b3 as Order service
  participant b4 as Database
  participant b5 as E-mail queue
  participant b6 as E-mail worker
  participant b7 as E-mail company
  b1->>b2: The customer confirms the order.
  b2->>b3: The site sends the cart.
  b3->>b4: The service saves the order.
  b3->>b5: It adds a message with the number of the order, and does not<br/>wait for the e-mail to be sent.
  b3->>b2: The site shows the confirmation.
  b5->>b6: The worker takes the next message.
  b6->>b6: It writes the e-mail in the language of the customer.
  b6->>b7: It sends the e-mail. Without an answer, it tries again some<br/>minutes later.
  b7-->>b6: The company says that the e-mail was accepted. ?
```

- **?** 9: No test covers the answer&#46;
