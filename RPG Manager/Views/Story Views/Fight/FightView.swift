//
//  FightView.swift
//  RPG Manager
//
//  Created by Anjali Narang  on 11/25/24.
//

import SwiftUI

struct FightView: View {

    @State private var showInfo: Bool = false

    @StateObject var viewModel: FightViewModel = FightViewModel()

    @EnvironmentObject var appState: AppState

    var body: some View {

        NavigationStack {

            VStack {

                if (!viewModel.fightOngoing) {

                    Spacer()

                    if let ended = viewModel.endedMessage {
                        Text(ended)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding()
                    }

                    SetupFightView(viewModel: viewModel)

                    Spacer()

                    Button("Start") {
                        viewModel.startFight()
                    }.disabled(!viewModel.shouldStart())

                    // say why Start is disabled
                    if let reason = viewModel.startBlockedReason() {
                        Text(reason)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Spacer()

                }

                else { // FIGHT SCREEN CONTENT

                    // who's turn is it
                    Text("\(viewModel.attacker?.characterName ?? "Unknown")'s Turn")
                        .font(.title)
                        .padding(.top)

                    // only the character's creator or the story creator can take its turn
                    if viewModel.attackerIsNPC {
                        // NPCs take their own turns
                        Text("\(viewModel.attacker?.characterName ?? "The NPC") is thinking…")
                            .foregroundColor(.secondary)
                    } else if !viewModel.canAct {
                        Text("Waiting for \(viewModel.attackerOwnerName())'s turn…")
                            .foregroundColor(.secondary)
                    } else {
                        Text(targetHint)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if let turnError = viewModel.turnError {
                        Text(turnError)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    // the two teams, each in a semicircle facing the other
                    HStack(spacing: 0) {
                        TeamArcView(team: 1, viewModel: viewModel)
                        TeamArcView(team: 2, viewModel: viewModel)
                    }
                    .frame(height: 330)
                    .padding(.horizontal, 8)

                    // latest outcome (kept in the layout so things don't jump when it appears)
                    Text(viewModel.showOutcomeStr)
                        .font(.callout)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .frame(minHeight: 40)
                        .padding(.horizontal)
                        .opacity(viewModel.showOutcome ? 1 : 0)

                    // each button takes an equal share of the row (maxWidth: .infinity),
                    // so they stay evenly spaced
                    HStack { // actions view

                        Button {
                            viewModel.attackAction()
                            viewModel.showCharacterBag = false
                        } label: {
                            FightActionLabel(title: "attack", systemImage: "figure.fencing")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(actionsDisabled || viewModel.effectiveAttackTarget == nil)

                        Button {
                            viewModel.showCharacterBag.toggle()
                        } label: {
                            // same symbol as the Items tab
                            FightActionLabel(title: "use item", systemImage: "cross.vial.fill")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(actionsDisabled || viewModel.attackerConsumables.isEmpty)

                        Button {
                            viewModel.passAction()
                            viewModel.showCharacterBag = false
                        } label: {
                            FightActionLabel(title: "pass", systemImage: "chevron.forward.2")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(actionsDisabled)

                        Button {
                            viewModel.fleeAction()
                            viewModel.showCharacterBag = false
                        } label: {
                            FightActionLabel(title: "flee", systemImage: "figure.run")
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(actionsDisabled)

                    } // end actions view
                    .padding(.horizontal)

                    // item picker on its own full-width row: squeezed into the actions row,
                    // the "use" button could get pushed out on narrower phones
                    if (viewModel.showCharacterBag == true) {

                        HStack {

                            Picker("Consumables", selection: $viewModel.itemToConsume) {
                                Text("Pick an item").tag("")
                                ForEach(viewModel.attackerConsumables, id: \.self) { itemID in
                                    Text(viewModel.itemIdToItemName(itemID: itemID)).tag(itemID)
                                }
                            }
                            .pickerStyle(MenuPickerStyle())

                            // who it's used on: tap yourself or a teammate to change it
                            Text("on \(viewModel.character(viewModel.effectiveItemTarget)?.characterName ?? "self")")
                                .font(.caption)
                                .foregroundColor(.green)
                                .lineLimit(1)

                            Button("use") {
                                viewModel.consumeItemAction()
                                viewModel.showCharacterBag = false
                            }
                            .fixedSize() // never shrink the button away
                            .disabled(
                                viewModel.itemToConsume == ""
                                || viewModel.isWorking
                                || !viewModel.canAct
                            )

                        } // end use item hstack
                        .padding(.horizontal)
                        .padding(.top, 8)

                    } // end show character bag

                    Spacer()

                    HStack {
                        // stop ends the fight for everyone; leave only stops watching on this device
                        if viewModel.canControlEitherFighter {
                            Button {
                                viewModel.stopFight()
                            } label: {
                                FightActionLabel(title: "Stop", systemImage: "stop")
                            }
                            Spacer().frame(width: 40)
                        }
                        Button {
                            viewModel.leaveFight()
                        } label: {
                            FightActionLabel(title: "Leave", systemImage: "escape")
                        }
                    }
                    .padding(.bottom)

                } // end fight screen content

            }
            .navigationBarTitle("Fight")
            .navigationBarItems(

                leading: Button(action: {
                    showInfo = true
                }
                               ) {
                    Image(systemName: "info.circle")
                },

                trailing: Button(action: {}, label: {
                    NavigationLink(destination: FightListView()) {
                         Image(systemName: "list.bullet").accessibilityLabel("Fights")
                    }
                }
                                )
            )
            .sheet(isPresented: $showInfo) {
                InfoView()
            }

        }

    }

    private var actionsDisabled: Bool {
        viewModel.showOutcome || viewModel.isWorking || !viewModel.canAct
    }

    // tells the player what tapping does right now
    private var targetHint: String {
        if viewModel.showCharacterBag {
            return "Tap yourself or a teammate to use the item on them."
        }
        if viewModel.effectiveAttackTarget == nil {
            return "Tap someone on the other team to target them."
        }
        return "Targeting \(viewModel.character(viewModel.effectiveAttackTarget ?? "")?.characterName ?? "")."
    }

}

// one team's fighters, arranged in a semicircle that bulges away from the other team:
// team 1 on the left like "(", team 2 on the right like ")"
struct TeamArcView: View {

    let team: Int
    @ObservedObject var viewModel: FightViewModel

    private let tileWidth: CGFloat = 84
    private let tileHeight: CGFloat = 76

    var body: some View {

        let members = viewModel.fight.members(ofTeam: team)

        GeometryReader { geo in
            ZStack {
                ForEach(Array(members.enumerated()), id: \.element) { index, id in
                    FighterTile(characterID: id, viewModel: viewModel)
                        .frame(width: tileWidth, height: tileHeight)
                        .position(position(index: index, count: members.count, in: geo.size))
                }
            }
        }

    }

    // place the fighters along an arc (up to -60° to +60° for a full team). the middle of
    // the arc is furthest from the other team; the ends curve in toward it.
    private func position(index: Int, count: Int, in size: CGSize) -> CGPoint {

        let maxAngle = Double.pi / 3 // 60°: where the ends of a full team of 4 sit
        // the same 40° between neighbors no matter the team size, centered on the middle,
        // so a team of 2 or 3 stays close together instead of spreading to the ends
        let step = 2 * maxAngle / Double(Fight.maxTeamSize - 1)
        let angle = (Double(index) - Double(count - 1) / 2) * step

        // vertical: as spread out as the height allows
        let radius = max((size.height - tileHeight) / 2 / sin(maxAngle), 0)
        let y = size.height / 2 + CGFloat(sin(angle)) * radius

        // horizontal: the arc's middle sits at the outer edge, the ends move inward
        let outerX = tileWidth / 2
        let depth = max(size.width - tileWidth, 0) // how far inward the ends can go
        let inward = CGFloat(1 - cos(angle)) / CGFloat(1 - cos(maxAngle)) * depth * 0.6
        let x = team == 1 ? outerX + inward : size.width - outerX - inward

        return CGPoint(x: x, y: y)

    }

}

// one fighter on the fight screen: icon (with held item), name, and hp.
// tap to target them. faded when they've died or fled.
struct FighterTile: View {

    let characterID: String
    @ObservedObject var viewModel: FightViewModel

    var body: some View {

        let character = viewModel.character(characterID)
        let stats = viewModel.stats(characterID)
        let isAttacking = viewModel.attackingCharacterID == characterID
        let isOut = viewModel.isOut(characterID)
        let isDead = character?.alive == false
        let isAttackTarget = viewModel.canAct && viewModel.effectiveAttackTarget == characterID
        let isItemTarget = viewModel.canAct && viewModel.showCharacterBag && viewModel.effectiveItemTarget == characterID

        VStack(spacing: 2) {

            // character icon, with the held item's icon next to it
            HStack(spacing: 2) {

                ZStack {
                    if let iconURLString = character?.iconURL, let url = URL(string: iconURLString) {
                        IconView(url: url)
                            .grayscale(isDead ? 1 : 0) // dead: gray until revived
                    } else {
                        Image(systemName: "person.crop.circle.fill")
                            .resizable()
                            .scaledToFit()
                            .foregroundColor(.gray)
                            .frame(width: 30, height: 30)
                    }
                    if isOut {
                        // died or fled this fight
                        Image(systemName: isDead ? "xmark" : "figure.run")
                            .font(.headline.bold())
                            .foregroundColor(isDead ? .red : .orange)
                    }
                }
                .padding(3)
                .overlay(
                    Circle()
                        .stroke(isAttackTarget ? Color.red : (isItemTarget ? Color.green : (isAttacking ? Color.yellow : Color.clear)), lineWidth: 3)
                )

                if let holding = character?.heldItem,
                   let iconURLString = viewModel.getItem(itemID: holding).iconURL,
                   let url = URL(string: iconURLString) {
                    IconView(url: url)
                        .scaleEffect(0.7)
                        .frame(width: 22, height: 22)
                }

            }

            Text(character?.characterName ?? "Unknown")
                .font(isAttacking ? .caption.bold() : .caption)
                .lineLimit(1)

            ProgressView(value: Double(max(stats.hp, 0)), total: Double(max(stats.health, 1)))
                .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                .frame(width: 64)

            Text("\(stats.hp)/\(stats.health)")
                .font(.caption2)
                .foregroundColor(.secondary)

        }
        .opacity(isOut ? 0.35 : 1)
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.selectFighter(characterID)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)

    }

}

// pick up to 4 characters for each team
struct SetupFightView: View {

    @ObservedObject var viewModel: FightViewModel

    var body: some View {

        Text("Select Teams")
            .font(.largeTitle)
            .padding()

        HStack(alignment: .top) {
            TeamSetupColumn(team: 1, viewModel: viewModel)
                .frame(maxWidth: .infinity)
            Text("vs")
                .font(.headline)
                .foregroundColor(.secondary)
                .padding(.top, 4)
            TeamSetupColumn(team: 2, viewModel: viewModel)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal)

    }

}

struct TeamSetupColumn: View {

    let team: Int
    @ObservedObject var viewModel: FightViewModel

    var body: some View {

        let members = viewModel.teamIDs(team)

        VStack(spacing: 10) {

            Text("Team \(team)")
                .font(.headline)

            ForEach(members, id: \.self) { id in
                HStack(spacing: 6) {
                    if let iconURLString = viewModel.character(id)?.iconURL, let url = URL(string: iconURLString) {
                        IconView(url: url)
                            .grayscale(viewModel.character(id)?.alive == false ? 1 : 0) // dead: gray until revived
                    }
                    Text(viewModel.character(id)?.characterName ?? "Unknown")
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button {
                        viewModel.removeFromTeam(team, characterID: id)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .accessibilityLabel("Remove \(viewModel.character(id)?.characterName ?? "")")
                }
            }

            if members.count < Fight.maxTeamSize {
                Menu {
                    if viewModel.unpickedCharacters.isEmpty {
                        Text("no characters available")
                    }
                    ForEach(viewModel.unpickedCharacters, id: \.characterID) { character in
                        Button(character.characterName) {
                            viewModel.addToTeam(team, characterID: character.characterID)
                        }
                    }
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.title2)
                }
                .accessibilityLabel("Add to team \(team)")
            }

            Text("\(members.count)/\(Fight.maxTeamSize)")
                .font(.caption2)
                .foregroundColor(.secondary)

        }

    }

}

// a fight action button's label: icon above the text
struct FightActionLabel: View {

    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.title2)
                .frame(height: 28) // same height for every icon, so the text lines up
            Text(title)
        }
    }

}
