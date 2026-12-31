---
title: introducing gobble
date: 2026-12-30
---

We wanted a place where we could talk, share code and watch the world go by online, without renting a service or using Discord/Slack. With the ethos of everything being truly private.

A chat server, a git server, somewhere to run our builds, a feed of interesting links dropped into channels from RSS feeds. All of it on a machine we control, and all of it rebuildable from a single git repository with each level of the stack being declarative.

That became **gobble**.

## two painful days of CoreOS

The inital plan was to run Fedora CoreOS. It lasted about two days, ignition files suck and are stupidly verbose. The workflow of applying them was not instant enough for my impatient brain. The provisioning feels rigid and doesn't allow for mutable tweaks to a host rather a full rebuild is required and in turn results in a bunch of reboots which is far from ideal. 

We liked the idea of an operating system you describe rather than install, we opted for Nix instead. We also opted to use `comin`[https://github.com/nlewo/comin] which is a GitOps framework for delivering changes, Nix's build chain also gives you an effective way to run local builds and cleanly test your builds prior to applying, later we build a CI workflow to build confidence on pull requests for small edits. 

## the cluster grows up

The next week we started to build out a more production worthy stack using Flux. 

Flux does for the cluster what comin does for the OS: it watches git and makes reality match. The two share one common rule, `never restart k3s on deploy, only on reboot`. NixOS looks after the machine, Flux looks after what runs on it, and neither crosses the others concerns. 

```mermaid
flowchart LR
    git["Git repository<br/>the single source of truth"]
    comin["comin<br/>watches git"]
    flux["Flux<br/>watches git"]
    os["The operating system<br/>NixOS"]
    apps["Everything running<br/>on the cluster"]

    git --> comin --> os
    git --> flux --> apps
```

Next, we installed Matrix and opted for the `ess-helm` stack which bundles all the depedencies for Matrix, later we switch some of these out for self-managed components we want to handle more carefully. You can find the stack here[https://github.com/element-hq/ess-helm], this is built by Element under a non commerical license so all good to use this for our use-case.

## the Proxmox era

We rented a new server and put **Proxmox**, a virtualisation platform, on it. On top went three virtual machines, each with one job. A reusable Terraform module created them and NixOS was installed into each. They sat on a private network, behind a hardened host that only let a handful of things in however we later discovered the hosting provider was not happy with the degree of virtualisation and persistent >50% CPU usage accross shared cores which resulted in notices being served (oops!). 

Below is a basic explanation of how we had proxmox configured with HAProxy on the parent host acting as the gateway to Kubernetes services exposed from each VM. 

```mermaid
flowchart TB
    internet(("Internet"))

    subgraph host["One rented server running Proxmox"]
        proxy["Front door<br/>HAProxy and firewall"]

        subgraph private["Private network"]
            matrix["VM 1<br/>Matrix"]
            git["VM 2<br/>Git server"]
            runner["VM 3<br/>CI runner"]
        end
    end

    internet --> proxy
    proxy --> matrix
    proxy --> git
    runner -.->|"asks for jobs"| git
```

The logic was sound and we agreed it was the sane way to do it at the time, until Hostbrr got involved. A CI job runs arbitrary code, so it should never share a kernel with the chat server in an ideal world, but later I'll explain how this was not a reality on such a small VPS. Three machines meant three walls and more complexity and added virtualisation overheads that tripped us up in the end. 

The cost was that we were now operating a hypervisor, a firewall, a network address translator and three servers on one small box with multiple Kubernetes clusters and the associcated infrastructure of each.

We kept building through all of it: a CI runner, automated dependency updates with Renovate, Matrix hooked up to Flux, and  a small AI assistant bot that lived in chat for questions and small tasks. 

## the final refactor

An email from Hostbrr stating our persistent CPU usage was non-compliant with the shared VPS plan we were using and we could not utilise shared cores above 30% persistently, little did we know the full vCPU quota we were offered was not infact ours for use. 

This prompted a full re-think of how we kept this up. 

Proxmox went. The three VMs went. A single NixOS machine replaced all of it, running one Kubernetes cluster with one entry point. 

But I didn't want to lose the thing the three VMs gave us, which was isolation for CI. So the answer was **KubeVirt**, a way to run real virtual machines *inside* Kubernetes. Each CI runner is now a small VM managed like any other workload. It has its own kernel, so a malicious build can't touch the host, and it is boxed in by network rules that let it reach the internet and our git server and nothing else on the host. 

```mermaid
flowchart TB
    internet(("Internet"))
    people["Admins<br/>over WireGuard VPN"]

    subgraph box["One NixOS machine, encrypted disk"]
        subgraph cluster["Kubernetes cluster"]
            ingress["Ingress<br/>routes by hostname"]

            subgraph public["Public services"]
                matrix["Matrix chat<br/>and feed bridge"]
                git["Forgejo<br/>git and CI"]
            end

            subgraph private["Admin only"]
                admin["Admin pages<br/>dashboards"]
            end

            subgraph vm["Isolated VM"]
                runner["CI runner"]
            end

            guard["Guardrails<br/>Kyverno policies and CrowdSec"]
            db[("Databases<br/>and storage")]
        end
    end

    internet --> ingress
    people --> ingress
    ingress --> matrix
    ingress --> git
    ingress --> admin
    matrix --> db
    git --> db
    runner -.->|"asks for jobs"| git
    guard -.->|"watches"| ingress
```

## A word on security

The point of owning your communication is that you can trust it with full knowledge of the encapsulation and constriction you introduce yourself not relying on a EULA of a 3rd party, so the security went in from the start rather than being bolted on.

Some of the things we have considered are the following: 

- **The disk is encrypted.** If someone carried the server away, they would get nothing. After a reboot the machine waits to be unlocked, and I do that remotely over a separate SSH entrypoint for this operation.
- **The front door is small.** Only the web ports and the ones for video calls are open. Administration happens through a WireGuard VPN. Adding a person is a one-line pull request, and the VPN's secret key is made on the server and never leaves it.
- **Accounts are declared, not created.** Users exist because the config says so. Logins are key-only, with no passwords, and repeated bad guesses earn a ban. Users can be created on other matrix organisations and handled through the matrix-authentication-service but for persistent users these are creating manually. 
- **Chat is end-to-end encrypted.** Not even the server operator can read the messages. Calls and logins go through proper modern auth, and everything is TLS.
- **Registration is off and repos need a login.** You can't wander in and browse.
- **Everything is reviewable.** Renovate opens a pull request for every dependency update, so a change to the stack is always a diff that someone reads and approved. 


gobble is still growing. The plan is more of the same: security first and continue with NixOS - it's the goat.
