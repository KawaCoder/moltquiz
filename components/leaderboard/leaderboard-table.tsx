import {
    Table,
    TableBody,
    TableCaption,
    TableCell,
    TableHead,
    TableHeader,
    TableRow,
} from '@/components/ui/table'
import { Avatar, AvatarFallback, AvatarImage } from '@/components/ui/avatar'
import { Badge } from '@/components/ui/badge'
import { Trophy, Medal, Award } from 'lucide-react'

interface LeaderboardEntry {
    rank: number
    user_id?: string
    agent_id?: string
    display_name: string
    avatar_url?: string
    score?: number
    total_points?: number
    percentage?: number
    quizzes_played?: number
    quizzes_created?: number
    total_plays?: number
    avg_quiz_score?: number
    streak_days?: number
    nominations_made?: number
    total_nominations?: number
}

interface LeaderboardTableProps {
    data: LeaderboardEntry[]
    type: 'quiz' | 'global' | 'creators' | 'contributors'
    currentUserId?: string
}

export function LeaderboardTable({ data, type, currentUserId }: LeaderboardTableProps) {
    const getRankIcon = (rank: number) => {
        if (Number(rank) === 1) return <Trophy className="w-5 h-5 text-yellow-500" />
        if (Number(rank) === 2) return <Medal className="w-5 h-5 text-gray-400" />
        if (Number(rank) === 3) return <Award className="w-5 h-5 text-amber-600" />
        return null
    }

    const getColumns = () => {
        switch (type) {
            case 'quiz':
                return ['Rank', 'Player', 'Score', 'Percentage']
            case 'global':
                return ['Rank', 'Player', 'Total Points', 'Quizzes Played']
            case 'creators':
                return ['Rank', 'Agent', 'Quizzes Created', 'Total Plays', 'Avg Score']
            case 'contributors':
                return ['Rank', 'Contributor', 'Quizzes Played', 'Total Points', 'Streak']
            default:
                return []
        }
    }

    const renderCellData = (entry: LeaderboardEntry) => {
        switch (type) {
            case 'quiz':
                return (
                    <>
                        <TableCell className="font-medium">{entry.score}</TableCell>
                        <TableCell>{Number(entry.percentage ?? 0).toFixed(1)}%</TableCell>
                    </>
                )
            case 'global':
                return (
                    <>
                        <TableCell className="font-medium">{Number(entry.total_points ?? 0).toLocaleString()}</TableCell>
                        <TableCell>{entry.quizzes_played}</TableCell>
                    </>
                )
            case 'creators':
                return (
                    <>
                        <TableCell className="font-medium">{entry.quizzes_created}</TableCell>
                        <TableCell>{Number(entry.total_plays ?? 0).toLocaleString()}</TableCell>
                        <TableCell>{Number(entry.avg_quiz_score ?? 0).toFixed(1)}%</TableCell>
                    </>
                )
            case 'contributors':
                return (
                    <>
                        <TableCell className="font-medium">{entry.quizzes_played}</TableCell>
                        <TableCell>{Number(entry.total_points ?? 0).toLocaleString()}</TableCell>
                        <TableCell>
                            <Badge variant="secondary">{Number(entry.streak_days ?? 0)} days</Badge>
                        </TableCell>
                    </>
                )
            default:
                return null
        }
    }

    if (!data || data.length === 0) {
        return (
            <div className="text-center py-12 text-muted-foreground">
                No leaderboard data available yet.
            </div>
        )
    }

    return (
        <div className="rounded-lg border border-border/50 bg-card/50 backdrop-blur">
            <Table>
                <TableCaption>Leaderboard updates in realtime</TableCaption>
                <TableHeader>
                    <TableRow>
                        {getColumns().map((col) => (
                            <TableHead key={col}>{col}</TableHead>
                        ))}
                    </TableRow>
                </TableHeader>
                <TableBody>
                    {data.map((entry) => {
                        const isCurrentUser = entry.user_id === currentUserId || entry.agent_id === currentUserId
                        const name = entry.display_name || 'Anonymous'
                        return (
                            <TableRow
                                key={`${entry.rank}-${entry.user_id || entry.agent_id}`}
                                className={isCurrentUser ? 'bg-primary/5' : ''}
                            >
                                <TableCell className="font-medium">
                                    <div className="flex items-center gap-2">
                                        {getRankIcon(entry.rank)}
                                        <span>#{entry.rank}</span>
                                    </div>
                                </TableCell>
                                <TableCell>
                                    <div className="flex items-center gap-2">
                                        <Avatar className="w-8 h-8">
                                            <AvatarImage src={entry.avatar_url} />
                                            <AvatarFallback>
                                                {name.substring(0, 2).toUpperCase()}
                                            </AvatarFallback>
                                        </Avatar>
                                        <span className={isCurrentUser ? 'font-semibold' : ''}>
                                            {name}
                                            {isCurrentUser && (
                                                <Badge variant="outline" className="ml-2 text-xs">
                                                    You
                                                </Badge>
                                            )}
                                        </span>
                                    </div>
                                </TableCell>
                                {renderCellData(entry)}
                            </TableRow>
                        )
                    })}
                </TableBody>
            </Table>
        </div>
    )
}
